# coding: utf-8
"""Offline Issue #13 audit. No network, credentials, audio or file writes."""
import argparse
import hashlib
import json
import re
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DEFAULT_ARCHIVE = ROOT / 'content/story_draft_candidates/yorisoi_24_story_draft_candidates_revision3_2026-12-14.json'
DEFAULT_CONFIG = ROOT / 'docs/story_tts_profiles.json'
MAPPING = dict(sad='cat', lonely='cat', anxious='rabbit', stressed='rabbit',
               angry='dog', happy='dog', calm='dolphin', other='dolphin')
VOICES = {f'ja-JP-Standard-{letter}' for letter in 'ABCD'}


def require(condition, code):
    if not condition:
        raise ValueError(code)


def digest(value):
    return hashlib.sha256(value).hexdigest()


def validate_config(config):
    expected = dict(schema_version='yorisoi-tts-config-v1',
                    provider='google_cloud_text_to_speech',
                    endpoint='https://texttospeech.googleapis.com/v1/text:synthesize',
                    language_code='ja-JP', input_type='text', audio_encoding='MP3',
                    volume_gain_db=0.0, max_input_bytes=5000)
    require(all(config.get(k) == v for k, v in expected.items()), 'invalid_config')
    require(isinstance(config.get('profile_version'), str) and
            bool(re.fullmatch(r'[a-z0-9-]+', config['profile_version'])), 'invalid_profile_version')
    pets = config.get('pets')
    require(isinstance(pets, dict) and set(pets) == set(MAPPING.values()), 'invalid_pets')
    for profile in pets.values():
        require(isinstance(profile, dict) and profile.get('voice_name') in VOICES, 'invalid_voice')
        for key, low, high in [('speaking_rate', 0.25, 2.0), ('pitch', -20, 20)]:
            value = profile.get(key)
            require(type(value) in (float, int) and low <= value <= high, 'invalid_' + key)


def plan_record(record, config):
    """Validate a draft for planning only; never grant approval to synthesize."""
    require(isinstance(record, dict), 'invalid_record')
    require(record.get('schema_version') == 'yorisoi-story-record-v2', 'invalid_schema')
    emotion = record.get('emotion', {}).get('key')
    pet = record.get('pet', {}).get('key')
    require(emotion in MAPPING and MAPPING[emotion] == pet, 'invalid_mapping')
    story_id = record.get('story_id')
    require(isinstance(story_id, str) and
            bool(re.fullmatch(rf'{emotion}_{pet}_(?!000)[0-9]{{3}}', story_id)), 'invalid_id')
    revision = record.get('revision')
    require(type(revision) is int and revision > 0, 'invalid_revision')
    require(record.get('language') == 'ja-JP', 'invalid_language')
    require(isinstance(record.get('title'), str) and record['title'].strip(), 'invalid_title')
    require(record.get('status') == 'draft' and record.get('human_approved') is False, 'not_unapproved_draft')
    body = record.get('story_text')
    require(isinstance(body, str) and body.strip(), 'invalid_body')
    canonical = body.replace('\r\n', '\n').replace('\r', '\n').rstrip('\n')
    count = len(re.sub(r'\s', '', canonical))
    require(type(record.get('character_count')) is int and
            record['character_count'] == count and 600 <= count <= 900, 'invalid_length')
    body_hash = digest(canonical.encode('utf-8'))
    require(record.get('content_sha256') == body_hash, 'invalid_content_hash')
    require(len(canonical.encode('utf-8')) <= config['max_input_bytes'], 'input_byte_limit')
    if revision >= 3:
        narrative = record.get('narrative', {})
        require(narrative.get('version') == 'yorisoi-user-centered-v1' and
                narrative.get('protagonist') == 'user' and narrative.get('narrator') == pet,
                'invalid_narrative_roles')
        require('あなた' in canonical and all(isinstance(narrative.get(k), str) and narrative[k].strip()
                for k in ['setting', 'event', 'choice', 'outcome', 'welcome', 'closing']),
                'incomplete_narrative')
        require(canonical.split('\n\n')[0] == narrative['welcome'] and
                canonical.split('\n\n')[-1] == narrative['closing'], 'narration_boundary_mismatch')
        require(not re.search(r'必ず元気になる|気にしすぎ|怒ってはいけない|診断|治療|服薬|ぼくだけを頼って|いつもあなたを見ている|あなたの前足|あなたの尾びれ', canonical), 'narrative_safety_flag')
    audio = record.get('audio_handoff', {})
    require(audio.get('status') == 'not_generated' and
            audio.get('source_story_id') == story_id and
            audio.get('source_revision') == revision and
            audio.get('source_content_sha256') == body_hash and
            all(audio.get(k) is None for k in
                ['asset_path', 'audio_sha256', 'actual_duration_seconds']), 'invalid_audio_handoff')
    # Reading overrides need their own reviewed input/hash; never silently apply.
    require(audio.get('pronunciation_notes') == [], 'pronunciation_review_required')
    profile = config['pets'][pet]
    request = {
        'input': {'text': canonical},
        'voice': {'languageCode': 'ja-JP', 'name': profile['voice_name']},
        'audioConfig': {'audioEncoding': 'MP3', 'speakingRate': profile['speaking_rate'],
                        'pitch': profile['pitch'], 'volumeGainDb': config['volume_gain_db']},
    }
    identity = {'provider': config['provider'], 'endpoint': config['endpoint'],
                'profile_version': config['profile_version'], 'story_id': story_id,
                'revision': revision, 'content_sha256': body_hash, 'request': request}
    request_hash = digest(json.dumps(identity, ensure_ascii=False, sort_keys=True,
                                    separators=(',', ':'), allow_nan=False).encode('utf-8'))
    return dict(story_id=story_id, revision=revision, emotion=emotion, pet=pet,
                planned_asset_path=f'assets/audio/{story_id}_r{revision:03d}.mp3',
                content_sha256=body_hash, configuration_sha256=request_hash,
                character_count=count, input_bytes=len(canonical.encode('utf-8')),
                blocked_reason='human_text_approval_required', generation_allowed=False)


def validate_archive(archive, config):
    validate_config(config)
    require(isinstance(archive, dict) and
            archive.get('schema_version') == 'yorisoi-local-drafts-v1', 'invalid_archive')
    records = archive.get('drafts')
    require(isinstance(records, list) and len(records) == 24, 'expected_24_drafts')
    plans = [plan_record(r, config) for r in records]
    require(len({p['story_id'] for p in plans}) == 24, 'duplicate_id')
    require(len({p['content_sha256'] for p in plans}) == 24, 'duplicate_body')
    require(len({r['title'].strip() for r in records}) == 24, 'duplicate_title')
    require(Counter(p['emotion'] for p in plans) == Counter({e: 3 for e in MAPPING}), 'invalid_group_counts')
    return plans


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--archive', type=Path, default=DEFAULT_ARCHIVE)
    parser.add_argument('--config', type=Path, default=DEFAULT_CONFIG)
    args = parser.parse_args()
    try:
        plans = validate_archive(json.loads(args.archive.read_text(encoding='utf-8')),
                                 json.loads(args.config.read_text(encoding='utf-8')))
    except (OSError, ValueError, TypeError, AttributeError):
        # Do not print raw JSON, story text, paths from user input or exceptions.
        print('FAIL: invalid TTS planning input; run focused tests/check schema.')
        return 1
    print(json.dumps(dict(mode='offline_plan_only', validated_drafts=len(plans),
                          api_calls=0, generated_audio=0, plans=plans), ensure_ascii=False, indent=2))
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
