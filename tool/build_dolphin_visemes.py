"""Build debug Dolphin mouth cues from the archived VOICEVOX queries and WAVs."""
import argparse
import hashlib
import json
from pathlib import Path
import wave


def timeline(queries):
    """Each VOICEVOX segment is rounded at the 24 kHz / 256-sample hop."""
    runs = []

    def add(seconds, speed, sound):
        frames = round(seconds * 24000 / (256 * speed))
        if frames:
            if runs and runs[-1][1] == sound:
                runs[-1][0] += frames
            else:
                runs.append([frames, sound])

    for query in queries:
        speed = query['speedScale']
        add(query['prePhonemeLength'], speed, 'pau')
        for phrase in query['accent_phrases']:
            for mora in phrase['moras']:
                consonant = mora.get('consonant')
                if consonant is not None:
                    add(mora['consonant_length'], speed,
                        'pau' if consonant in ('p', 'b', 'm') else 'c')
                add(mora['vowel_length'], speed, mora['vowel'])
            if pause := phrase.get('pause_mora'):
                seconds = query.get('pauseLength')
                if seconds is None:
                    seconds = pause['vowel_length']
                add(seconds * query.get('pauseLengthScale', 1), speed, 'pau')
        add(query['postPhonemeLength'], speed, 'pau')
    return runs


def build(root):
    stories = {}
    for path in sorted(root.glob('*dolphin*/r*/*/query.json')):
        record = json.loads(path.with_name('record.json').read_text())
        wav, = path.parent.glob('*.wav')
        digest = hashlib.sha256(wav.read_bytes()).hexdigest()
        if digest != record['audioSha256']:
            raise ValueError(f'Audio hash mismatch for {wav}')
        runs = timeline(json.loads(path.read_text()))
        with wave.open(str(wav), 'rb') as audio:
            if (audio.getframerate() != 24000 or
                    audio.getnframes() != sum(length for length, _ in runs) * 256):
                raise ValueError(f'Timing does not match {wav}')
        stories[digest] = runs
    if not stories:
        raise ValueError('No Dolphin queries found')
    return {'version': 1, 'stories': stories}


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('archive', type=Path)
    parser.add_argument('output', type=Path)
    args = parser.parse_args()
    args.output.write_text(json.dumps(build(args.archive), separators=(',', ':')) + '\n')
