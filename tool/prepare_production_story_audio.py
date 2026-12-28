"""Issue #45: encode and verify an unpublished local MP3 review bundle."""
import argparse
from contextlib import nullcontext
from array import array
import json
import math
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import wave

from prepare_local_narrations import validate_envelope
from prepare_story_review import verify_final
from voicevox_story_audio import ROOT, canonical, require, sha, write_json

RATE = 24000
MORA_HOP = 256
FRAME_SAMPLES = 576  # MPEG-2 Layer III
FRAME_BYTES = 288   # 96 kbps CBR at 24 kHz
SETTINGS = dict(codec='libmp3lame', bitrateKbps=96, bitrateMode='CBR',
                sampleRateHz=RATE, channels=1, xingInfo=True, id3v2=False)
FLAGS = dict(status='draft', humanApproved=False, audioApproved=False,
             audioStatus='in_review', isActive=False, approvalStatus='draft')
VOWELS = dict(a='open', i='wide', u='rounded_small', e='wide_open', o='rounded')


def phoneme_runs(queries):
    """Use VOICEVOX's per-phoneme quantization, including chunk-end silence."""
    runs = []

    def add(seconds, speed, sound):
        require(0 <= seconds < 600 and 0 < speed <= 2 and isinstance(sound, str),
                'invalid_query_segment')
        length = round(seconds * RATE / (MORA_HOP * speed)) * MORA_HOP
        if not length:
            return
        if runs and runs[-1][1] == sound:
            runs[-1][0] += length
        else:
            runs.append([length, sound])

    for query in queries:
        speed = query['speedScale']
        add(query['prePhonemeLength'], speed, 'pau')
        for phrase in query['accent_phrases']:
            for mora in phrase['moras']:
                consonant = mora.get('consonant')
                if consonant is not None:
                    add(mora['consonant_length'], speed, consonant)
                add(mora['vowel_length'], speed, mora['vowel'])
            pause = phrase.get('pause_mora')
            if pause:
                length = query.get('pauseLength')
                if length is None:
                    length = pause['vowel_length']
                add(length * query.get('pauseLengthScale', 1), speed, 'pau')
        add(query['postPhonemeLength'], speed, 'pau')
    return runs


def viseme(sound):
    if sound in ('pau', 'sil', 'cl', 'p', 'b', 'm', 'py', 'by', 'my'):
        return 'closed'
    return VOWELS.get(sound, 'rest')


def ff(ffmpeg, args):
    return subprocess.run([ffmpeg, '-nostdin', '-hide_banner', *args],
                          capture_output=True, check=True)


def encode(ffmpeg, source, target):
    ff(ffmpeg, ['-loglevel', 'error', '-xerror', '-i', str(source), '-map', '0:a:0',
                '-map_metadata', '-1', '-c:a', SETTINGS['codec'], '-b:a',
                f"{SETTINGS['bitrateKbps']}k", '-ar', str(RATE), '-ac', '1',
                '-write_xing', '1', '-id3v2_version', '0', '-n', str(target)])


def unsigned(data, offset, size):
    return int.from_bytes(data[offset:offset + size], 'big')


def gapless_tags(mp3):
    # No ID3 or CRC is emitted by this profile. MPEG-2 mono side info is 9 bytes.
    require(len(mp3) >= 2 * FRAME_BYTES and mp3[:3] == b'\xff\xf3\xa4' and
            mp3[3] >> 6 == 3 and mp3[13:17] == b'Info', 'wrong_mp3_format')
    flags = unsigned(mp3, 17, 4)
    require(flags == 15, 'missing_gapless_index')
    count, size = unsigned(mp3, 21, 4), unsigned(mp3, 25, 4)
    require(size == len(mp3) == (count + 1) * FRAME_BYTES, 'mp3_frame_size_mismatch')
    # Info + flags + frame count + bytes + TOC + quality, then the LAME layout.
    field = 13 + 8 + 4 + 4 + 100 + 4 + 21
    delay_padding = unsigned(mp3, field, 3)
    delay, padding = delay_padding >> 12, delay_padding & 4095
    require(delay > 0 and padding > 0, 'missing_encoder_delay_or_padding')
    return dict(encodedFrameCount=count, encodedSamples=count * FRAME_SAMPLES,
                encoderDelaySamples=delay, encoderPaddingSamples=padding)


def decode(ffmpeg, path):
    result = ff(ffmpeg, ['-loglevel', 'debug', '-xerror', '-err_detect', 'explode',
                         '-i', str(path), '-map', '0:a:0', '-f', 's16le', 'pipe:1'])
    events = re.findall(rb'demuxer injecting skip (\d+) / discard (\d+)', result.stderr)
    require(bool(events), 'decoder_gapless_metadata_missing')
    return pcm(result.stdout), dict(
        decodedLeadingTrimSamples=max(int(skip) for skip, _ in events),
        decodedTrailingTrimSamples=max(int(discard) for _, discard in events))


def pcm(data):
    result = array('h', data)
    if sys.byteorder != 'little':
        result.byteswap()
    return result


def wav_samples(path):
    with wave.open(str(path), 'rb') as wav:
        require((wav.getframerate(), wav.getnchannels(), wav.getsampwidth()) ==
                (RATE, 1, 2), 'wrong_wav_format')
        return pcm(wav.readframes(wav.getnframes()))


def alignment(source, decoded):
    """Find lag on high-energy windows distributed across the entire narration."""
    require(len(source) == len(decoded) and len(source) >= RATE, 'decoded_length_mismatch')
    offsets, correlations = [], []
    width, search = 2048, 1152
    for index in range(9):
        left, right = index * len(source) // 9, (index + 1) * len(source) // 9
        last = len(source) - width - search
        first = min(max(left, search), last)
        candidates = range(first, max(first+1, min(right, last)), width)
        start = max(candidates, key=lambda pos: sum(s*s for s in source[pos:pos+width:8]))
        reference = source[start:start+width:8]
        energy = sum(s*s for s in reference)
        require(energy > 0, 'silent_alignment_region')

        def score(lag):
            other = decoded[start+lag:start+lag+width:8]
            power = sum(s*s for s in other)
            return (sum(a*b for a, b in zip(reference, other)) /
                    math.sqrt(energy * power)) if power else -1.0

        # Check every candidate lag. A coarse grid can miss the peak at 0.
        lag = max(range(-search, search+1), key=score)
        offsets.append(lag)
        correlations.append(score(lag))
    require(max(map(abs, offsets)) <= 1 and min(correlations) >= .98,
            'decoded_waveform_out_of_sync')
    return dict(windowCount=len(offsets), offsetSamples=offsets,
                maxAbsOffsetSamples=max(map(abs, offsets)),
                minCorrelation=round(min(correlations), 6))


def loudness(ffmpeg, path):
    result = ff(ffmpeg, ['-nostats', '-i', str(path), '-af', 'ebur128=peak=true',
                         '-f', 'null', '-'])
    summary = result.stderr.rsplit(b'Summary:', 1)[-1]
    integrated = re.search(rb'\bI:\s+(-?[\d.]+) LUFS', summary)
    peak = re.search(rb'Peak:\s+(-?[\d.]+) dBFS', summary)
    require(integrated is not None and peak is not None, 'loudness_measurement_missing')
    return float(integrated[1]), float(peak[1])


def fallback(decoded, identity):
    frame = RATE * 40 // 1000
    rms = [math.sqrt(sum(s*s for s in block)/len(block))/32768
           for i in range(0, len(decoded), frame) if (block := decoded[i:i+frame])]
    reference = max(.01, sorted(rms)[int((len(rms)-1)*.95)])
    result = dict(schemaVersion='yorisoi-speech-envelope-v1', **identity, frameMs=40,
                  durationMs=round(len(decoded)*1000/RATE),
                  levels=[0 if v < .008 else round(min(1, v/reference), 3) for v in rms])
    validate_envelope(result, dict(audioSha256=identity['audioSha256'],
                                   durationSeconds=len(decoded)/RATE))
    return result


def build_story(ffmpeg, version, root, source, item, generate):
    wav = source/item['audioFile']
    queries = json.loads((wav.parent/'query.json').read_text())
    pcm_source = wav_samples(wav)
    runs = phoneme_runs(queries)
    require(sum(n for n, _ in runs) == len(pcm_source), 'query_wav_timeline_mismatch')
    config = dict(encoding=SETTINGS, ffmpegVersion=version,
                  sourceConfigurationSha256=item['configurationSha256'],
                  sourceWavSha256=item['audioSha256'], querySha256=item['querySha256'])
    fingerprint = sha(canonical(config))
    sid, revision = item['storyId'], item['revision']
    tag = f'r{revision:03d}'
    stem = f'{sid}_{tag}'
    parent = Path('audio/ja-JP')/item['emotion']/item['petType']/sid/tag/fingerprint
    relative = parent/(stem+'.mp3')
    target = root/relative
    if generate:
        target.parent.mkdir(parents=True, exist_ok=False)
        encode(ffmpeg, wav, target)
    mp3 = target.read_bytes()
    require(len(mp3) <= 10*1024*1024, 'mp3_too_large')
    trim = gapless_tags(mp3)
    decoded, decoder_trim = decode(ffmpeg, target)
    require(trim['encodedSamples']-trim['encoderDelaySamples']-
            trim['encoderPaddingSamples'] == len(decoded) and
            trim['encodedSamples']-sum(decoder_trim.values()) == len(decoded),
            'gapless_sample_count_mismatch')
    sync = alignment(pcm_source, decoded)
    source_lufs, _ = loudness(ffmpeg, wav)
    lufs, peak = loudness(ffmpeg, target)
    clipped = sum(s in (-32768, 32767) for s in decoded)
    gain_delta = round(lufs-source_lufs, 1)
    require(clipped == 0 and peak < 0 and abs(gain_delta) <= .5,
            'mp3_loudness_or_peak_out_of_range')
    identity = dict(storyId=sid, revision=revision, audioSha256=sha(mp3))
    lip = dict(schemaVersion='yorisoi-phoneme-timeline-v1', **identity,
               petType=item['petType'], sourceWavSha256=item['audioSha256'],
               querySha256=item['querySha256'], sampleRateHz=RATE,
               clock='gapless-decoded-pcm', decodedSamples=len(decoded),
               runs=[[n, phoneme, viseme(phoneme)] for n, phoneme in runs])
    files = {}
    for key, suffix, data in (
        ('lipSync', '.lipsync.json', lip),
        ('speechEnvelope', '.envelope.json', fallback(decoded, identity)),
    ):
        path = target.with_suffix(suffix)
        if generate:
            write_json(path, data)
        else:
            require(json.loads(path.read_text()) == data, 'sidecar_payload_mismatch')
        files[key] = dict(path=path.relative_to(root).as_posix(),
                          sha256=sha(path.read_bytes()), sizeBytes=path.stat().st_size)
    return dict(**identity, **FLAGS, title=item['title'], emotion=item['emotion'],
                petType=item['petType'], credit=item['credit'], voice=item['voice'],
                synthesisSettings=item['settings'],
                sourceRevision=revision, sourceContentSha256=item['contentSha256'],
                spokenTextSha256=item.get('spokenTextSha256', item['contentSha256']),
                encodingConfiguration=config, configurationSha256=fingerprint,
                contentType='audio/mpeg', sizeBytes=len(mp3),
                durationSeconds=len(decoded)/RATE, decodedSamples=len(decoded),
                audioFile=relative.as_posix(), proposedObjectPath=relative.as_posix(),
                proposedAssetPath=f'assets/audio/{stem}.mp3',
                audioPath=None, audioUrl=None, **files, timing=dict(**trim, **decoder_trim,
                    samplesPerPhonemeHop=MORA_HOP, **sync),
                measurements=dict(integratedLufs=lufs, sourceIntegratedLufs=source_lufs,
                    deltaLufs=gain_delta, truePeakDbtp=peak, clippedSamples=clipped))


def checksum_rows(root, manifest, files):
    names = {'manifest.json'}
    for row in manifest['stories']:
        names.update((row['audioFile'], row['lipSync']['path'], row['speechEnvelope']['path']))
    require(files == names, 'package_file_set_mismatch')
    return ''.join(f'{sha((root/name).read_bytes())}  {name}\n' for name in sorted(names))


def process(source, output, ffmpeg, generate):
    source, output = source.resolve(), output.resolve()
    require(output != source and source not in output.parents and
            ROOT != output and ROOT not in output.parents, 'output_must_be_separate')
    verify_final(source)
    version = ff(ffmpeg, ['-version']).stdout.decode().splitlines()[0].split()[2]
    manifest_file = source/'manifest.json'
    original = json.loads(manifest_file.read_text())
    if generate:
        require(not output.exists(), 'new_output_required')
        output.parent.mkdir(parents=True, exist_ok=True)
    stage = (tempfile.TemporaryDirectory(prefix='.issue45-', dir=output.parent)
             if generate else nullcontext(output))
    with stage as work:
        root = Path(work)
        stories = []
        for item in original['stories']:
            row = build_story(ffmpeg, version, root, source, item, generate)
            stories.append(row)
            print(f"{row['storyId']} {row['durationSeconds']:.3f}s {row['sizeBytes']} bytes",
                  flush=True)
        manifest = dict(schemaVersion='yorisoi-production-audio-review-v1', **FLAGS,
                        sourceArchiveSha256=original['sourceArchiveSha256'],
                        sourceManifestSha256=sha(manifest_file.read_bytes()), stories=stories)
        if generate:
            write_json(root/'manifest.json', manifest)
        else:
            require(json.loads((root/'manifest.json').read_text()) == manifest,
                    'manifest_payload_mismatch')
        files = {p.relative_to(root).as_posix() for p in root.rglob('*') if p.is_file()}
        sums = checksum_rows(root, manifest, files - {'SHA256SUMS'})
        if generate:
            (root/'SHA256SUMS').write_text(sums)
            require(not output.exists(), 'new_output_required')
            root.rename(output)
        else:
            require((root/'SHA256SUMS').read_text() == sums, 'package_checksums_mismatch')
    print(f'{len(stories)} stories verified, {sum(r["sizeBytes"] for r in stories)} MP3 bytes')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('action', choices=('generate', 'verify'))
    parser.add_argument('--source', type=Path, required=True)
    parser.add_argument('--output', type=Path, required=True)
    parser.add_argument('--ffmpeg', default=shutil.which('ffmpeg') or 'ffmpeg')
    args = parser.parse_args()
    process(args.source, args.output, args.ffmpeg, args.action == 'generate')


if __name__ == '__main__':
    main()
