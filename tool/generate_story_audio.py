# coding: utf-8
"""Offline by default. Explicitly authorized, pre-release Cloud TTS batch tool.

Never changes story records, Flutter assets, approval or publication settings.
"""
import argparse
import base64
import binascii
import contextlib
import datetime as dt
import fcntl
import json
import math
import os
from pathlib import Path
import re
import shutil
import struct
import subprocess
import tempfile
import time
import urllib.error
import urllib.request
import wave

from validate_tts_plan import (ROOT, DEFAULT_ARCHIVE, DEFAULT_CONFIG, digest,
                               require, validate_archive)

MAX_AUDIO_BYTES = 10 * 1024 * 1024


class AudioError(Exception):
    """Safe codes only: never include provider payloads or credentials."""
    def __init__(self, code):
        self.code = code
        super().__init__(code)


def canonical(value):
    return json.dumps(value, ensure_ascii=False, sort_keys=True,
                      separators=(',', ':'), allow_nan=False).encode('utf-8')


def request_for(record, config):
    profile = config['pets'][record['pet']['key']]
    return {'input': {'text': record['story_text'].replace('\r\n', '\n').replace('\r', '\n').rstrip('\n')},
            'voice': {'languageCode': 'ja-JP', 'name': profile['voice_name']},
            'audioConfig': {'audioEncoding': 'MP3', 'speakingRate': profile['speaking_rate'],
                            'pitch': profile['pitch'], 'volumeGainDb': config['volume_gain_db']}}


def validate_authorization(auth, plans, project):
    """Local human attestation, not a Firebase or publication approval."""
    require(auth.get('schema_version') == 'yorisoi-tts-authorization-v1', 'invalid_authorization')
    require(auth.get('project_id') == project and
            bool(re.fullmatch(r'[a-z][a-z0-9-]{4,61}[a-z0-9]', project)), 'invalid_project')
    require(auth.get('billing_authorized') is True, 'billing_not_authorized')
    require(type(auth.get('max_requests')) is int and 1 <= auth['max_requests'] <= 48, 'invalid_budget')
    require(isinstance(auth.get('reviewer_id'), str) and
            bool(re.fullmatch(r'[A-Za-z0-9_-]{1,64}', auth['reviewer_id'])), 'invalid_reviewer')
    try:
        reviewed = dt.datetime.fromisoformat(auth['reviewed_at'].replace('Z', '+00:00'))
        require(reviewed.tzinfo is not None and reviewed <= dt.datetime.now(dt.timezone.utc), 'invalid_review_time')
    except (KeyError, TypeError, ValueError):
        raise ValueError('invalid_review_time') from None
    entries = auth.get('stories')
    require(isinstance(entries, list), 'invalid_review_entries')
    keys = [(e.get('story_id'), e.get('revision')) for e in entries if isinstance(e, dict)]
    require(len(keys) == len(entries) and len(set(keys)) == len(keys), 'duplicate_review')
    indexed = dict(zip(keys, entries))
    for plan in plans:
        entry = indexed.get((plan['story_id'], plan['revision']), {})
        require(entry.get('content_sha256') == plan['content_sha256'] and
                entry.get('configuration_sha256') == plan['configuration_sha256'] and
                all(entry.get(k) is True for k in
                    ['text_reviewed', 'safety_reviewed', 'rights_reviewed', 'read_aloud_reviewed']),
                'human_tts_review_required')


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None  # Never forward Authorization headers to another endpoint.


class GoogleTts:
    def __init__(self, project, token_provider=None, opener=None):
        self.project = project
        self.token_provider = token_provider or self.adc_token
        self.opener = opener or urllib.request.build_opener(NoRedirect())

    @staticmethod
    def adc_token():
        try:
            result = subprocess.run(['gcloud', 'auth', 'application-default', 'print-access-token', '--quiet'],
                                    capture_output=True, check=True, timeout=30, text=True)
            token = result.stdout.strip()
            if not token or any(c.isspace() for c in token):
                raise AudioError('credentials_unavailable')
            return token
        except (OSError, subprocess.SubprocessError):
            raise AudioError('credentials_unavailable') from None

    def synthesize(self, request):
        token = self.token_provider()
        req = urllib.request.Request('https://texttospeech.googleapis.com/v1/text:synthesize',
                                     data=canonical(request), method='POST',
                                     headers={'Authorization': 'Bearer ' + token,
                                              'x-goog-user-project': self.project,
                                              'Content-Type': 'application/json; charset=utf-8'})
        try:
            with self.opener.open(req, timeout=90) as response:
                raw = response.read(14 * 1024 * 1024 + 1)
        except urllib.error.HTTPError as error:
            # Do not read/print backend error bodies or request/response headers.
            code = {400: 'invalid_request', 401: 'unauthenticated', 403: 'permission_denied',
                    429: 'rate_limited'}.get(error.code, 'delivery_unknown')
            error.close()
            raise AudioError(code) from None
        except (OSError, urllib.error.URLError):
            raise AudioError('delivery_unknown') from None
        try:
            if len(raw) > 14 * 1024 * 1024:
                raise ValueError()
            payload = json.loads(raw)
            audio = base64.b64decode(payload['audioContent'], validate=True)
            if not audio or len(audio) > MAX_AUDIO_BYTES:
                raise ValueError()
            return audio
        except (ValueError, KeyError, TypeError, binascii.Error):
            raise AudioError('invalid_audio_response') from None


def mp3_frames(data):
    """Strict MPEG Layer III frame walk, including optional ID3v2/ID3v1 tags."""
    if not data or len(data) > MAX_AUDIO_BYTES:
        raise AudioError('invalid_mp3')
    offset = 0
    if data.startswith(b'ID3'):
        if len(data) < 10 or data[3] not in (3, 4) or any(v & 128 for v in data[6:10]):
            raise AudioError('invalid_mp3')
        size = sum(v << shift for v, shift in zip(data[6:10], [21, 14, 7, 0]))
        offset = 10 + size + (10 if data[3] == 4 and data[5] & 16 else 0)
    end = len(data) - (128 if len(data) >= 128 and data[-128:-125] == b'TAG' else 0)
    frames, seconds = 0, 0.0
    while offset < end:
        if offset + 4 > end:
            raise AudioError('truncated_mp3')
        h = int.from_bytes(data[offset:offset+4], 'big')
        version, layer = (h >> 19) & 3, (h >> 17) & 3
        bitrate_index, rate_index = (h >> 12) & 15, (h >> 10) & 3
        if h >> 21 != 0x7ff or version == 1 or layer != 1 or bitrate_index in (0, 15) or rate_index == 3:
            raise AudioError('invalid_mp3')
        rates = [44100, 48000, 32000]
        sample_rate = rates[rate_index] // (1 if version == 3 else 2 if version == 2 else 4)
        table = ([0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320]
                 if version == 3 else [0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160])
        length = (144 if version == 3 else 72) * table[bitrate_index] * 1000 // sample_rate + ((h >> 9) & 1)
        if offset + length > end:
            raise AudioError('truncated_mp3')
        frames += 1
        seconds += (1152 if version == 3 else 576) / sample_rate
        offset += length
    if frames < 2 or not math.isfinite(seconds) or seconds <= 0:
        raise AudioError('invalid_mp3')
    return {'frame_count': frames, 'frame_duration_seconds': seconds}


def decode_mp3(data):
    """Full decoder validation; a frame header alone is never proof of audio."""
    metadata = mp3_frames(data)
    ffmpeg = shutil.which('ffmpeg')
    if not ffmpeg:
        raise AudioError('ffmpeg_required')
    with tempfile.TemporaryDirectory(prefix='yorisoi-tts-') as folder:
        source, target = Path(folder) / 'input.mp3', Path(folder) / 'decoded.wav'
        source.write_bytes(data)
        try:
            subprocess.run([ffmpeg, '-nostdin', '-v', 'error', '-xerror', '-i', str(source),
                            '-map', '0:a:0', '-ac', '1', '-ar', '16000', '-c:a', 'pcm_s16le',
                            '-t', '600', str(target)], capture_output=True, check=True, timeout=60)
            with wave.open(str(target), 'rb') as audio:
                duration = audio.getnframes() / audio.getframerate()
                pcm = audio.readframes(audio.getnframes())
            samples = struct.iter_unpack('<h', pcm)
            if not 0 < duration < 600 or not any(abs(v[0]) > 10 for v in samples):
                raise AudioError('empty_or_silent_audio')
        except (OSError, subprocess.SubprocessError, wave.Error, ZeroDivisionError):
            raise AudioError('mp3_decode_failed') from None
    return dict(metadata, actual_duration_seconds=duration,
                duration_target_met=120 <= duration <= 180)


def save_json(path, value):
    """Atomic journal update. Only generated sidecars; never source JSON."""
    temporary = path.with_suffix('.tmp')
    with open(temporary, 'w', encoding='utf-8') as out:
        os.chmod(temporary, 0o600)
        json.dump(value, out, ensure_ascii=False, indent=2, allow_nan=False)
        out.flush()
        os.fsync(out.fileno())
    os.replace(temporary, path)


class Batch:
    def __init__(self, output, client, validator=decode_mp3, sleep=time.sleep, stop=lambda: False):
        self.output = Path(output).resolve()
        self.client, self.validator, self.sleep, self.stop = client, validator, sleep, stop

    def run(self, records, plans, config, max_requests):
        self.output.mkdir(parents=True, exist_ok=True, mode=0o700)
        with open(self.output / '.batch.lock', 'a') as lock:
            try:
                fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            except BlockingIOError:
                raise AudioError('batch_busy') from None
            return self._run_locked(records, plans, config, max_requests)

    def _run_locked(self, records, plans, config, max_requests):
        results = []
        # Count every recorded dispatch, including interrupted/failed jobs.
        used = sum(json.loads(p.read_text())['attempts'] for p in self.output.glob('*/*/journal.json'))
        for record, plan in zip(records, plans):
            if self.stop():
                break
            folder = self.output / f"{plan['story_id']}_r{plan['revision']:03d}" / plan['configuration_sha256']
            folder.mkdir(parents=True, exist_ok=True, mode=0o700)
            journal = folder / 'journal.json'
            mp3 = folder / Path(plan['planned_asset_path']).name
            state = json.loads(journal.read_text()) if journal.exists() else {
                **plan, 'attempts': 0, 'state': 'not_started', 'status': 'draft',
                'human_approved': False, 'audio_status': 'not_generated',
                'asset_path': None, 'audio_sha256': None, 'actual_duration_seconds': None,
                'audio_review': {'reviewed': False, 'reviewer_id': None, 'reviewed_at': None}}
            # Existing success is checked locally; never repeat its API request.
            if state['state'] == 'generated_unreviewed':
                if not mp3.exists() or digest(mp3.read_bytes()) != state['audio_sha256']:
                    raise AudioError('existing_output_corrupt')
                self.validator(mp3.read_bytes())
                results.append({'story_id': plan['story_id'], 'outcome': 'reused_unreviewed'})
                continue
            if state['state'] not in ('not_started', 'rate_limited') or mp3.exists():
                results.append({'story_id': plan['story_id'], 'outcome': 'blocked_existing_' + state['state']})
                continue  # Including dispatching after crash: no accidental repeat billing.
            while state['attempts'] < 2 and used < max_requests and not self.stop():
                state.update(state='dispatching', attempts=state['attempts'] + 1)
                save_json(journal, state)  # durable BEFORE dispatch
                used += 1
                try:
                    data = self.client.synthesize(request_for(record, config))
                    # Preserve response BEFORE decoding, even if validation fails.
                    with open(mp3, 'xb') as out:
                        os.chmod(mp3, 0o600)
                        out.write(data)
                        out.flush()
                        os.fsync(out.fileno())
                    info = self.validator(data)
                    state.update(state='generated_unreviewed', audio_status='in_review', audio_sha256=digest(data),
                                 generated_at=dt.datetime.now(dt.timezone.utc).isoformat(),
                                 profile_version=config['profile_version'], provider=config['provider'],
                                 voice=request_for(record, config)['voice'],
                                 audio_config=request_for(record, config)['audioConfig'], **info)
                    save_json(journal, state)
                    break
                except AudioError as error:
                    state.update(state=error.code)
                    save_json(journal, state)
                    if error.code == 'rate_limited' and state['attempts'] < 2 and used < max_requests:
                        self.sleep(2)
                        continue
                    break
            results.append({'story_id': plan['story_id'], 'outcome': state['state'], 'attempts': state['attempts']})
            if state['state'] in ('unauthenticated', 'permission_denied', 'credentials_unavailable', 'rate_limited'):
                break  # Avoid a 24-job auth/quota failure cascade.
        return {'requests_recorded_total': used, 'results': results, 'stopped': self.stop()}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--archive', type=Path, default=DEFAULT_ARCHIVE)
    parser.add_argument('--config', type=Path, default=DEFAULT_CONFIG)
    parser.add_argument('--story-id', help='Omit to plan/process all 24 stories.')
    parser.add_argument('--execute', action='store_true')
    parser.add_argument('--allow-billable', action='store_true')
    parser.add_argument('--authorization', type=Path)
    parser.add_argument('--project')
    parser.add_argument('--output', type=Path)
    args = parser.parse_args()
    try:
        archive = json.loads(args.archive.read_text(encoding='utf-8'))
        config = json.loads(args.config.read_text(encoding='utf-8'))
        plans = validate_archive(archive, config)
        records = archive['drafts']
        if args.story_id:
            pairs = [(r, p) for r, p in zip(records, plans) if p['story_id'] == args.story_id]
            require(len(pairs) == 1, 'unknown_story')
            records, plans = map(list, zip(*pairs))
        if not args.execute:
            print(json.dumps({'mode': 'dry_run', 'api_calls': 0, 'plans': plans}, indent=2))
            return 0
        require(args.allow_billable and args.authorization and args.project and args.output,
                'explicit_execution_authorization_required')
        output = args.output.resolve()
        require(output != ROOT and ROOT not in output.parents, 'output_must_be_outside_repository')
        auth = json.loads(args.authorization.read_text(encoding='utf-8'))
        validate_authorization(auth, plans, args.project)
        require(shutil.which('gcloud') is not None, 'gcloud_required')
        require(shutil.which('ffmpeg') is not None, 'ffmpeg_required')
        result = Batch(output, GoogleTts(args.project)).run(records, plans, config, auth['max_requests'])
        print(json.dumps(result, indent=2))
        return 0 if len(result['results']) == len(plans) and all(
            r['outcome'] in ('generated_unreviewed', 'reused_unreviewed') for r in result['results']) else 1
    except KeyboardInterrupt:
        print('STOPPED: any dispatching journal is delivery-unknown; do not delete/retry it blindly.')
        return 130
    except AudioError as error:
        print('BLOCKED: ' + error.code)
        return 1
    except (ValueError, OSError, TypeError, AttributeError, KeyError) as error:
        # Only our short snake_case validation codes; never raw parser/OS errors.
        code = str(error) if isinstance(error, ValueError) and re.fullmatch(r'[a-z_]{1,80}', str(error)) else 'invalid_input_or_output'
        print('BLOCKED: ' + code)
        return 1


if __name__ == '__main__':
    raise SystemExit(main())
