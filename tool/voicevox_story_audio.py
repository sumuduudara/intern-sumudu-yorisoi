# coding: utf-8
"""Local-only draft WAV generation/server. Never publishes or modifies stories."""
import argparse
import contextlib
import datetime
import fcntl
import hashlib
import io
import json
import math
import os
from pathlib import Path
import re
import struct
import time
import urllib.parse
import urllib.request
import wave
from http.server import ThreadingHTTPServer, BaseHTTPRequestHandler

from validate_tts_plan import ROOT, DEFAULT_ARCHIVE, DEFAULT_CONFIG, validate_archive, require

PROFILES = ROOT / 'docs/voicevox_story_profiles.json'
DEFAULT_OUTPUT = Path.home() / 'Yorisoi_Local_Story_Audio' / 'voicevox-user-centered-r3'


def sha(data):
    return hashlib.sha256(data).hexdigest()


def canonical(value):
    return json.dumps(value, ensure_ascii=False, sort_keys=True,
                      separators=(',', ':'), allow_nan=False).encode('utf-8')


def wav_info(data):
    require(44 < len(data) < 40_000_000, 'invalid_wav_size')
    with wave.open(io.BytesIO(data), 'rb') as audio:
        require(audio.getnchannels() == 1 and audio.getframerate() == 24000 and
                audio.getsampwidth() == 2 and audio.getcomptype() == 'NONE', 'invalid_wav_format')
        frames = audio.getnframes()
        pcm = audio.readframes(frames)
        require(len(pcm) == frames * 2, 'truncated_wav')
        duration = frames / 24000
        require(0 < duration < 600 and any(abs(x[0]) > 10 for x in struct.iter_unpack('<h', pcm)), 'silent_or_invalid_wav')
        return {'durationSeconds': duration, 'audioSha256': sha(data)}


def write_json(path, value):
    tmp = path.with_suffix('.tmp')
    with open(tmp, 'w', encoding='utf-8') as out:
        os.chmod(tmp, 0o600)
        json.dump(value, out, ensure_ascii=False, indent=2, allow_nan=False)
        out.flush()
        os.fsync(out.fileno())
    os.replace(tmp, path)


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


class Engine:
    def __init__(self, base='http://127.0.0.1:50021'):
        require(base in ('http://127.0.0.1:50021', 'http://localhost:50021'), 'engine_must_be_local')
        self.base = base
        # Ignore proxy environment variables; draft text never goes to a proxy.
        self.opener = urllib.request.build_opener(urllib.request.ProxyHandler({}), NoRedirect())

    def request(self, path, payload=None, post=False):
        request = urllib.request.Request(self.base + path, data=canonical(payload) if payload is not None else None,
                                         method='POST' if post else 'GET',
                                         headers={'Content-Type': 'application/json'})
        with self.opener.open(request, timeout=180) as response:
            data = response.read(40_000_001)
        require(len(data) <= 40_000_000, 'response_too_large')
        return data

    def metadata(self):
        return json.loads(self.request('/version')), json.loads(self.request('/speakers'))

    def synthesize(self, text, profile, settings):
        speaker = str(profile['style_id'])
        chunks = split_text(text)
        queries, pcm = [], []
        for index, chunk in enumerate(chunks):
            path = '/audio_query?' + urllib.parse.urlencode({'text': chunk, 'speaker': speaker})
            query = json.loads(self.request(path, post=True))
            query.update(settings, speedScale=profile['speedScale'])
            data = self.request('/synthesis?' + urllib.parse.urlencode(
                {'speaker': speaker, 'enable_interrogative_upspeak': 'true'}), query, post=True)
            wav_info(data)
            with wave.open(io.BytesIO(data), 'rb') as audio:
                pcm.append(audio.readframes(audio.getnframes()))
            queries.append(query)
            print(f'  chunk {index+1}/{len(chunks)} complete', flush=True)
        output = io.BytesIO()
        with wave.open(output, 'wb') as audio:
            audio.setnchannels(1)
            audio.setsampwidth(2)
            audio.setframerate(24000)
            audio.writeframes(b''.join(pcm))
        return output.getvalue(), queries


def split_text(text, limit=80):
    # Keep every original character. Split at sentence punctuation only; no
    # paraphrasing, omission, padding, or sentence-level pronunciation edits.
    sentences = re.findall(r'[^。！？]+[。！？]*|[。！？]+', text)
    require(''.join(sentences) == text, 'text_split_mismatch')
    chunks, current = [], ''
    for sentence in sentences:
        require(len(sentence) <= 160, 'sentence_requires_manual_chunk_review')
        if current and len(current) + len(sentence) > limit:
            chunks.append(current)
            current = ''
        current += sentence
    if current:
        chunks.append(current)
    require(''.join(chunks) == text, 'text_split_mismatch')
    return chunks


def load_inputs():
    archive = json.loads(DEFAULT_ARCHIVE.read_text(encoding='utf-8'))
    validate_archive(archive, json.loads(DEFAULT_CONFIG.read_text()))
    profiles = json.loads(PROFILES.read_text(encoding='utf-8'))
    require(profiles['schema_version'] == 'yorisoi-voicevox-profiles-v1', 'invalid_profiles')
    for profile in profiles['pets'].values():
        require(type(profile['style_id']) is int and
                0.5 <= profile['speedScale'] <= 2 and isinstance(profile['local_generation_permitted'], bool), 'invalid_profile')
    return archive, profiles


def generate(output, engine, archive, profiles, limit=None, *, archive_path=DEFAULT_ARCHIVE, readings=None):
    output = output.resolve()
    require(ROOT != output and ROOT not in output.parents, 'output_must_be_outside_repository')
    output.mkdir(parents=True, exist_ok=True, mode=0o700)
    with open(output / '.generation.lock', 'a') as lock:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        version, speakers = engine.metadata()
        available = {(sp['speaker_uuid'], st['id']) for sp in speakers for st in sp['styles']}
        manifest = {'schemaVersion': 'yorisoi-local-story-audio-v1', 'status': 'draft',
                    'humanApproved': False, 'audioApproved': False,
                    'sourceArchiveSha256': sha(archive_path.read_bytes()), 'stories': [], 'blocked': []}
        dispatched = 0
        for record in archive['drafts']:
            profile = profiles['pets'][record['pet']['key']]
            story_id, revision = record['story_id'], record['revision']
            if not profile['local_generation_permitted']:
                manifest['blocked'].append({'storyId': story_id, 'reason': 'voice_terms_unverified'})
                continue
            require((profile['speaker_uuid'], profile['style_id']) in available, 'voice_identity_mismatch')
            identity = dict(storyId=story_id, revision=revision, contentSha256=record['content_sha256'],
                            engineVersion=version, profileVersion=profiles['profile_version'],
                            voice=profile, settings=profiles['settings'], chunkingVersion='sentences-80-v1')
            spoken = (readings or {}).get(story_id, record['story_text'])
            if spoken != record['story_text']:
                identity['spokenTextSha256'] = sha(spoken.encode())
            fingerprint = sha(canonical(identity))
            folder = output / story_id / f'r{revision:03d}' / fingerprint
            folder.mkdir(parents=True, exist_ok=True)
            audio_path = folder / f'{story_id}_r{revision:03d}.wav'
            journal = folder / 'record.json'
            try:
                if journal.exists():
                    stored = json.loads(journal.read_text())
                    require(stored.get('state') == 'generated_unreviewed' and audio_path.exists(), 'interrupted_or_failed_job_requires_review')
                    data = audio_path.read_bytes()
                    info = wav_info(data)
                    require(info['audioSha256'] == stored['audioSha256'], 'existing_audio_changed')
                    entry = stored['entry']
                else:
                    if limit is not None and dispatched >= limit:
                        continue
                    require(not audio_path.exists(), 'untracked_audio_exists')
                    write_json(journal, {'state': 'dispatching', **identity, 'configurationSha256': fingerprint})
                    dispatched += 1
                    print('Generating ' + story_id, flush=True)
                    data, query = engine.synthesize(spoken, profile, profiles['settings'])
                    info = wav_info(data)
                    with open(audio_path, 'xb') as out:
                        os.chmod(audio_path, 0o600)
                        out.write(data)
                    entry = {**identity, **info, 'title': record['title'], 'emotion': record['emotion']['key'],
                             'petType': record['pet']['key'], 'configurationSha256': fingerprint,
                             'querySha256': sha(canonical(query)), 'credit': profile['credit'],
                             'audioFile': str(audio_path.relative_to(output)),
                             'status': 'draft', 'humanApproved': False, 'audioApproved': False}
                    write_json(journal, {'state': 'generated_unreviewed', **info, 'entry': entry,
                                         'generatedAt': datetime.datetime.now(datetime.timezone.utc).isoformat()})
                    # Query is saved locally for reproducibility, never served by HTTP.
                    write_json(folder / 'query.json', query)
                    time.sleep(1)
                manifest['stories'].append(entry)
                write_json(output / 'manifest.json', manifest)
            except (ValueError, OSError, KeyError, wave.Error):
                manifest['blocked'].append({'storyId': story_id, 'reason': 'generation_or_validation_failed'})
                print('Blocked ' + story_id, flush=True)
                write_json(output / 'manifest.json', manifest)
        write_json(output / 'manifest.json', manifest)
        return manifest


def handler_for(output):
    output = output.resolve()

    class Handler(BaseHTTPRequestHandler):
        def log_message(self, *args):
            pass

        def do_OPTIONS(self):
            self.do_GET(head=True)

        def do_HEAD(self):
            self.do_GET(head=True)

        def do_GET(self, head=False):
            origin = self.headers.get('Origin')
            if origin:
                parsed = urllib.parse.urlparse(origin)
                if parsed.scheme != 'http' or parsed.hostname not in ('localhost', '127.0.0.1') or parsed.username:
                    self.send_error(403)
                    return
            path = urllib.parse.urlparse(self.path).path.lstrip('/')
            try:
                manifest = json.loads((output / 'manifest.json').read_text())
                allowed = {'manifest.json': 'application/json'}
                if (output / 'narrations.json').is_file():
                    allowed['narrations.json'] = 'application/json'
                allowed.update({r['audioFile']: 'audio/wav' for r in manifest['stories']})
                allowed.update({str(Path(r['audioFile']).with_suffix('.envelope.json')): 'application/json'
                                for r in manifest['stories'] if r.get('petType') in ('cat', 'rabbit', 'dog', 'dolphin')})
                if path == 'dolphin_wav_visemes.json':
                    require(manifest.get('schemaVersion') == 'yorisoi-local-story-audio-v1' and
                            manifest.get('status') == 'draft' and
                            manifest.get('humanApproved') is False and
                            manifest.get('audioApproved') is False, 'not_debug_draft')
                    allowed[path] = 'application/json'
                    target = Path(__file__).with_name('dolphin_wav_visemes.json')
                else:
                    require(path in allowed, 'not_available')
                    target = (output / path).resolve()
                    require(output in target.parents, 'invalid_path')
                # Never serve altered PCM or a sidecar from another audio file.
                for item in manifest['stories']:
                    if path == item['audioFile']:
                        require(sha(target.read_bytes()) == item['audioSha256'], 'audio_hash_mismatch')
                    elif path == str(Path(item['audioFile']).with_suffix('.envelope.json')):
                        require(json.loads(target.read_text())['audioSha256'] == item['audioSha256'],
                                'envelope_audio_mismatch')
                size = target.stat().st_size
                start, end = 0, size - 1
                byte_range = self.headers.get('Range')
                if byte_range:
                    match = re.fullmatch(r'bytes=(\d+)-(\d*)', byte_range)
                    require(match is not None, 'invalid_range')
                    start = int(match[1])
                    end = min(int(match[2]) if match[2] else end, end)
                    if not 0 <= start <= end:
                        self.send_response(416)
                        self.send_header('Content-Range', f'bytes */{size}')
                        self.end_headers()
                        return
                self.send_response(206 if byte_range else 200)
                self.send_header('Content-Type', allowed[path])
                self.send_header('Content-Length', str(end-start+1))
                self.send_header('Accept-Ranges', 'bytes')
                self.send_header('Cache-Control', 'no-store')
                if byte_range:
                    self.send_header('Content-Range', f'bytes {start}-{end}/{size}')
                if origin:
                    self.send_header('Access-Control-Allow-Origin', origin)
                    self.send_header('Vary', 'Origin')
                    self.send_header('Access-Control-Allow-Headers', 'Range')
                    self.send_header('Access-Control-Allow-Methods', 'GET, HEAD, OPTIONS')
                    self.send_header('Access-Control-Expose-Headers', 'Content-Range, Content-Length, Accept-Ranges')
                self.end_headers()
                if not head:
                    with open(target, 'rb') as source:
                        source.seek(start)
                        remaining = end-start+1
                        while remaining:
                            chunk = source.read(min(65536, remaining))
                            if not chunk:
                                break
                            self.wfile.write(chunk)
                            remaining -= len(chunk)
            except (ValueError, OSError, KeyError):
                self.send_error(404)
    return Handler


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('action', choices=['plan', 'generate', 'serve'])
    parser.add_argument('--output', type=Path, default=DEFAULT_OUTPUT)
    parser.add_argument('--limit', type=int)
    parser.add_argument('--port', type=int, default=8895)
    args = parser.parse_args()
    if args.action == 'serve':
        ThreadingHTTPServer(('127.0.0.1', args.port), handler_for(args.output)).serve_forever()
        return
    archive, profiles = load_inputs()
    if args.action == 'plan':
        print(json.dumps({'stories': len(archive['drafts']), 'pets': profiles['pets']}, ensure_ascii=False, indent=2))
    else:
        manifest = generate(args.output, Engine(), archive, profiles, args.limit)
        print(json.dumps({'generated': len(manifest['stories']), 'blocked': manifest['blocked']}, ensure_ascii=False))
        if manifest['blocked']:
            raise SystemExit(1)


if __name__ == '__main__':
    try:
        main()
    except KeyboardInterrupt:
        print('Stopped. Preserve journals; interrupted synthesis is not automatically retried.')
        raise SystemExit(130)
    except (ValueError, OSError, KeyError, wave.Error):
        print('Blocked: invalid input, unavailable engine, or existing output needs review.')
        raise SystemExit(1)
