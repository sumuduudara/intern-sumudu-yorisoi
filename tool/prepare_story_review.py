"""Issue #44: build a separate, unapproved listening set without editing r003."""
import argparse
import json
from pathlib import Path
import shutil

from build_cat_speech_envelopes import envelope
from prepare_local_narrations import narration_catalog, verify
from validate_tts_plan import DEFAULT_ARCHIVE, DEFAULT_CONFIG, require, validate_archive
from voicevox_story_audio import DEFAULT_OUTPUT, ROOT, Engine, generate, load_inputs, sha, write_json

ARCHIVE = DEFAULT_ARCHIVE.with_name('issue44_review.json')
OUTPUT = DEFAULT_OUTPUT.with_name('issue44-review')
FINAL_OUTPUT = DEFAULT_OUTPUT.with_name('issue44-final-review')
FINAL_DOG_PROFILE = ROOT / 'docs/voicevox_issue44_dog_profile.json'
READINGS = {
    'sad_cat_001': {'一行': 'イチギョウ', '空になった便箋': 'カラになった便箋', '札': 'フダ'},
    'sad_cat_002': {'一針': 'ひとはり'},
    'lonely_cat_001': {'木の実': 'キノミ'},
    'lonely_cat_004': {'一行': 'イチギョウ'},
    'stressed_rabbit_002': {'空の浅い箱': 'カラの浅い箱'},
    'anxious_rabbit_001': {'札': 'フダ'},
    'anxious_rabbit_003': {'札': 'フダ'},
    'angry_dog_003': {'札': 'フダ'},
    'lonely_cat_006': {'札': 'フダ'},
    'other_dolphin_004': {'札': 'フダ'},
    'happy_dog_003': {'空の紙袋': 'カラの紙袋'},
}


def reading(record):
    text = record['story_text']
    for source, kana in READINGS.get(record['story_id'], {}).items():
        require(source in text, 'reading_target_missing')
        text = text.replace(source, kana)
    return text


def final_dog_profiles():
    data = json.loads(FINAL_DOG_PROFILE.read_text())
    return dict(profile_version=data['profileVersion'],
                engine_version=data['engineVersion'],
                pets={'dog': data['voice']}, settings=data['settings'])


def final_inputs():
    archive = json.loads(ARCHIVE.read_text())
    validate_archive(archive, json.loads(DEFAULT_CONFIG.read_text()))
    readings = {r['story_id']: reading(r) for r in archive['drafts']
                if r['story_id'] in READINGS}
    return archive, readings


def verify_final(output):
    archive, readings = final_inputs()
    manifest = json.loads((output/'manifest.json').read_text())
    require(json.loads((output/'readings.json').read_text()) == readings and
            (output/'manuscripts.json').read_bytes() == ARCHIVE.read_bytes() and
            json.loads((output/'narrations.json').read_text()) == narration_catalog(archive),
            'review_metadata_mismatch')
    result = verify(output, archive, manifest, archive_path=ARCHIVE, readings=readings,
                    profile_overrides={'dog': final_dog_profiles()})
    listen = output/'listen'
    expected = set()
    for entry in manifest['stories']:
        wav = output/entry['audioFile']
        expected.add(wav.name)
        require(sha((listen/wav.name).read_bytes()) == entry['audioSha256'],
                'listening_audio_mismatch')
        require(json.loads(wav.with_suffix('.envelope.json').read_text()) ==
                envelope(wav, entry['audioSha256']), 'envelope_level_mismatch')
    require({p.name for p in listen.glob('*.wav')} == expected, 'wrong_listening_set')
    print('Verified final review:', len(result))
    return result


def generate_final_dog(output):
    archive, readings = final_inputs()
    require(not output.exists() and not output.is_symlink(), 'new_output_required')
    dogs = {**archive, 'drafts': [r for r in archive['drafts'] if r['pet']['key'] == 'dog']}
    profiles = final_dog_profiles()
    engine = Engine()
    version, _ = engine.metadata()
    require(version == profiles['engine_version'], 'engine_changed')
    manifest = generate(output, engine, dogs, profiles, archive_path=ARCHIVE, readings=readings)
    require(len(manifest['stories']) == 6 and not manifest['blocked'], 'incomplete_dog_audio')
    for entry in manifest['stories']:
        wav = output/entry['audioFile']
        write_json(wav.with_suffix('.envelope.json'), envelope(wav, entry['audioSha256']))
    print('Generated unapproved Dog WAVs:', len(manifest['stories']))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument('--verify-only', action='store_true')
    mode.add_argument('--verify-final', action='store_true')
    mode.add_argument('--generate-final-dog', action='store_true')
    parser.add_argument('--output', type=Path)
    args = parser.parse_args()
    if args.verify_final:
        verify_final(args.output or FINAL_OUTPUT)
        return
    if args.generate_final_dog:
        if args.output is None:
            parser.error('--generate-final-dog requires --output')
        generate_final_dog(args.output)
        return
    if args.output is not None:
        parser.error('--output is supported with --verify-final or --generate-final-dog')
    check = args.verify_only
    original, profiles = load_inputs()
    old = json.loads((DEFAULT_OUTPUT/'manifest.json').read_text())
    verify(DEFAULT_OUTPUT, original, old)
    archive = json.loads(ARCHIVE.read_text())
    validate_archive(archive, json.loads(DEFAULT_CONFIG.read_text()))
    require(archive['source_archive_sha256'] == sha(DEFAULT_ARCHIVE.read_bytes()), 'wrong_parent')
    readings = {}
    require(not OUTPUT.is_symlink(), 'invalid_review_directory')
    if not check:
        OUTPUT.mkdir(mode=0o700, exist_ok=True)
    for before, after in zip(original['drafts'], archive['drafts']):
        sid = after['story_id']
        require(all(before[k] == after[k] for k in ('story_id', 'emotion', 'pet', 'title')), 'wrong_story')
        changed = before['story_text'] != after['story_text']
        require(after['revision'] == before['revision'] + int(changed), 'wrong_revision')
        if sid in READINGS:
            readings[sid] = reading(after)
        elif not changed and not check:
            entry = next(e for e in old['stories'] if e['storyId'] == sid)
            folder = (DEFAULT_OUTPUT/entry['audioFile']).parent
            dest = OUTPUT/folder.relative_to(DEFAULT_OUTPUT)
            if not dest.exists():
                shutil.copytree(folder, dest)
    if check:
        manifest = json.loads((OUTPUT/'manifest.json').read_text())
    else:
        engine = Engine()
        version, _ = engine.metadata()
        require(all(e['engineVersion'] == version for e in old['stories']), 'engine_changed')
        manifest = generate(OUTPUT, engine, archive, profiles, archive_path=ARCHIVE, readings=readings)
    require(len(manifest['stories']) == 24 and not manifest['blocked'], 'incomplete_audio')
    for entry in manifest['stories']:
        wav = OUTPUT/entry['audioFile']
        require(OUTPUT.resolve() in wav.resolve().parents, 'audio_path_escape')
        path = wav.with_suffix('.envelope.json')
        measured = envelope(wav, entry['audioSha256'])
        if check or path.exists():
            require(json.loads(path.read_text()) == measured, 'old_envelope_mismatch')
        else:
            write_json(path, measured)
    report = verify(OUTPUT, archive, manifest, archive_path=ARCHIVE, readings=readings)
    require(all(row['durationGuidelineMet'] for row in report), 'duration_outside_guideline')
    for name, data in [('validation', report), ('narrations', narration_catalog(archive)), ('readings', readings)]:
        target = OUTPUT/(name + '.json')
        if check:
            require(json.loads(target.read_text()) == data, 'review_metadata_mismatch')
        else:
            write_json(target, data)
    listen = OUTPUT/'listen'
    if not check:
        listen.mkdir(exist_ok=True)
    for entry in manifest['stories']:
        if entry['storyId'] in readings or entry['revision'] == 4:
            wav = OUTPUT/entry['audioFile']
            link = listen/wav.name
            if not check and not link.exists():
                link.symlink_to('../' + entry['audioFile'])
            require(link.resolve() == wav.resolve(), 'incorrect_listening_link')
    print('Verified:', len(report))


if __name__ == '__main__':
    main()
