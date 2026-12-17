"""Measure existing local Cat PCM. No synthesis, editing, or publishing."""
import argparse
import hashlib
import json
import math
from pathlib import Path
import struct
import wave

from voicevox_story_audio import DEFAULT_OUTPUT, write_json


def envelope(path, expected_hash, frame_ms=40):
    data = path.read_bytes()
    if hashlib.sha256(data).hexdigest() != expected_hash:
        raise ValueError('audio_hash_mismatch')
    with wave.open(str(path), 'rb') as audio:
        if audio.getnchannels() != 1 or audio.getsampwidth() != 2:
            raise ValueError('expected_mono_pcm16')
        rate, frames = audio.getframerate(), audio.getnframes()
        width = rate * frame_ms // 1000
        values = []
        while True:
            block = audio.readframes(width)
            if not block:
                break
            samples = [v[0] / 32768 for v in struct.iter_unpack('<h', block)]
            values.append(math.sqrt(sum(v*v for v in samples) / len(samples)))
    reference = max(0.01, sorted(values)[int((len(values)-1)*.95)])
    # Absolute noise gate preserves real pauses; no random syllable animation.
    levels = [0 if v < .008 else round(min(1, v/reference), 3) for v in values]
    return dict(schemaVersion='yorisoi-speech-envelope-v1', audioSha256=expected_hash,
                frameMs=frame_ms, durationMs=round(frames/rate*1000), levels=levels)


def build(root, pets=('cat',)):
    manifest = json.loads((root/'manifest.json').read_text())
    result = []
    for item in manifest['stories']:
        if item['petType'] not in pets:
            continue
        audio = root/item['audioFile']
        target = audio.with_suffix('.envelope.json')
        value = envelope(audio, item['audioSha256'])
        if target.exists():
            if json.loads(target.read_text()) != value:
                raise ValueError('existing_envelope_differs')
        else:
            write_json(target, value)
        result.append(item['storyId'])
    return result


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output', type=Path, default=DEFAULT_OUTPUT)
    args = parser.parse_args()
    print(json.dumps({'measuredCatStories': build(args.output), 'audioModified': False}))
