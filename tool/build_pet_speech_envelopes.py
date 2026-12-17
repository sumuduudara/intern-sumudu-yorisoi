"""Measure all 24 existing local WAVs. Never synthesize or edit any audio."""
import argparse
import json
from pathlib import Path

from build_cat_speech_envelopes import build
from voicevox_story_audio import DEFAULT_OUTPUT


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output', type=Path, default=DEFAULT_OUTPUT)
    args = parser.parse_args()
    print(json.dumps({'measuredStories': build(args.output, ('cat', 'rabbit', 'dog', 'dolphin')),
                      'audioModified': False}))
