"""Issue #14 offline contract/policy checks. No network, writes or cloud SDK.

Planning is not upload authorization, publication approval or a Rules emulator.
"""
import argparse
import hashlib
import json
import math
from pathlib import Path
import re

from validate_tts_plan import (ROOT, DEFAULT_ARCHIVE, DEFAULT_CONFIG, MAPPING,
                               validate_archive)

TEMPLATE = ROOT / 'docs/audio_storage_plan_template.json'
MAX_BYTES = 10 * 1024 * 1024
CACHE_CONTROL = 'private, no-store, max-age=0'


def require(condition, code):
    if not condition:
        raise ValueError(code)


def is_hash(value):
    return isinstance(value, str) and re.fullmatch(r'[0-9a-f]{64}', value) is not None


def is_bucket(value):
    # Deliberately use a conservative <=63-character bucket subset for this plan.
    return (isinstance(value, str) and 3 <= len(value) <= 63
            and re.fullmatch(r'[a-z0-9][a-z0-9.-]*[a-z0-9]', value) is not None
            and not any(x in value for x in ['..', '.-', '-.'])
            and re.fullmatch(r'[0-9]+(?:\.[0-9]+){3}', value) is None)


def object_path(emotion, pet, story_id, revision, configuration_hash):
    require(isinstance(emotion, str) and isinstance(pet, str)
            and emotion in MAPPING and MAPPING[emotion] == pet, 'invalid_mapping')
    require(isinstance(story_id, str) and
            re.fullmatch(rf'{emotion}_{pet}_(?!000)[0-9]{{3}}', story_id), 'invalid_story_id')
    require(type(revision) is int and revision > 0, 'invalid_revision')
    require(is_hash(configuration_hash), 'invalid_configuration_hash')
    tag = f'r{revision:03d}'
    return f'audio/ja-JP/{emotion}/{pet}/{story_id}/{tag}/{configuration_hash}/{story_id}_{tag}.mp3'


def validate_object(row):
    require(isinstance(row, dict) and set(row) ==
            {'storyId', 'emotion', 'petType', 'revision', 'audioStorage'}, 'invalid_object_record')
    a = row['audioStorage']
    keys = {'schemaVersion', 'bucket', 'objectPath', 'revisionTag', 'sourceRevision',
            'sourceContentSha256', 'configurationSha256', 'audioSha256', 'generation',
            'sizeBytes', 'durationSeconds', 'contentType', 'cacheControl', 'audioStatus', 'audioApproved'}
    require(isinstance(a, dict) and set(a) == keys and
            a['schemaVersion'] == 'yorisoi-audio-object-v1', 'invalid_audio_storage')
    expected = object_path(row['emotion'], row['petType'], row['storyId'],
                           row['revision'], a['configurationSha256'])
    require(a['objectPath'] == expected, 'invalid_object_path')
    require(type(a['sourceRevision']) is int and a['sourceRevision'] == row['revision']
            and a['revisionTag'] == f"r{row['revision']:03d}", 'source_revision_mismatch')
    require(is_hash(a['sourceContentSha256']), 'invalid_source_hash')
    require(a['bucket'] is None or is_bucket(a['bucket']), 'invalid_bucket')
    require(a['contentType'] == 'audio/mpeg' and a['cacheControl'] == CACHE_CONTROL,
            'invalid_delivery_metadata')
    require(a['audioStatus'] in {'not_generated', 'in_review', 'ready', 'rejected'}
            and type(a['audioApproved']) is bool, 'invalid_audio_status')
    require(a['audioApproved'] == (a['audioStatus'] == 'ready'), 'audio_approval_mismatch')
    payload = [a[k] for k in ['audioSha256', 'generation', 'sizeBytes', 'durationSeconds']]
    if a['audioStatus'] == 'not_generated':
        require(all(v is None for v in payload), 'unproduced_audio_has_metadata')
    elif a['audioStatus'] == 'ready' or any(v is not None for v in payload):
        require(is_hash(a['audioSha256']), 'invalid_audio_hash')
        require(isinstance(a['generation'], str) and len(a['generation']) <= 30
                and re.fullmatch(r'[1-9][0-9]*', a['generation']), 'invalid_generation')
        require(type(a['sizeBytes']) is int and 0 < a['sizeBytes'] <= MAX_BYTES, 'invalid_size')
        duration = a['durationSeconds']
        require(type(duration) in (int, float) and math.isfinite(duration)
                and 0 < duration < 600, 'invalid_duration')
    if a['audioStatus'] == 'ready':
        require(is_bucket(a['bucket']), 'ready_bucket_missing')
    return expected


def validate_plan(plan):
    require(isinstance(plan, dict) and set(plan) ==
            {'schemaVersion', 'mode', 'billingAuthorized', 'bucket', 'sourceArchiveCanonicalSha256', 'objects'},
            'invalid_plan_schema')
    require(plan['schemaVersion'] == 'yorisoi-audio-storage-plan-v1'
            and plan['mode'] == 'planning_only' and plan['billingAuthorized'] is False,
            'planning_only_required')
    require(plan['bucket'] is None or is_bucket(plan['bucket']), 'invalid_bucket')
    require(plan['sourceArchiveCanonicalSha256'] is None or is_hash(plan['sourceArchiveCanonicalSha256']), 'invalid_archive_hash')
    rows = plan['objects']
    require(isinstance(rows, list) and len(rows) <= 24, 'invalid_objects')
    ids, paths = set(), set()
    for row in rows:
        path = validate_object(row)
        require(row['storyId'] not in ids and path not in paths, 'duplicate_story_or_path')
        require(row['audioStorage']['bucket'] == plan['bucket'], 'bucket_mismatch')
        require(row['audioStorage']['audioStatus'] == 'not_generated'
                and row['audioStorage']['audioApproved'] is False, 'plan_cannot_approve_audio')
        ids.add(row['storyId']); paths.add(path)
    return paths


def build_plan(archive, tts_config, template):
    validate_plan(template)
    require(template['objects'] == [], 'template_must_be_empty')
    # Reuse the exact Issue #13 Google MP3 request/configuration identity.
    plans = validate_archive(archive, tts_config)
    rows = []
    for p in plans:
        rows.append(dict(storyId=p['story_id'], emotion=p['emotion'], petType=p['pet'],
            revision=p['revision'], audioStorage=dict(
                schemaVersion='yorisoi-audio-object-v1', bucket=template['bucket'],
                objectPath=object_path(p['emotion'], p['pet'], p['story_id'], p['revision'], p['configuration_sha256']),
                revisionTag=f"r{p['revision']:03d}", sourceRevision=p['revision'],
                sourceContentSha256=p['content_sha256'], configurationSha256=p['configuration_sha256'],
                audioSha256=None, generation=None, sizeBytes=None, durationSeconds=None,
                contentType='audio/mpeg', cacheControl=CACHE_CONTROL,
                audioStatus='not_generated', audioApproved=False)))
    archive_hash = hashlib.sha256(json.dumps(archive, ensure_ascii=False, sort_keys=True,
        separators=(',', ':'), allow_nan=False).encode()).hexdigest()
    result = dict(template, objects=rows, sourceArchiveCanonicalSha256=archive_hash)
    validate_plan(result)
    return result


def can_read(authenticated, operation, library, story, row):
    """Pure specification oracle for tests; never a production authorization API."""
    try:
        validate_object(row)
        a = row['audioStorage']
        return (authenticated is True and operation == 'get'
                and library['schemaVersion'] == 'yorisoi-story-data-v1'
                and library['publicationStatus'] == 'approved' and library['language'] == 'ja-JP'
                and story['isActive'] is True and story['humanApproved'] is True
                and story['approvalStatus'] == 'approved_text' and story['audioStatus'] == 'ready'
                and story['language'] == 'ja-JP' and type(story['audioSourceRevision']) is int
                and story['audioSourceRevision'] == row['revision']
                and type(story['revision']) is int and story['revision'] == row['revision']
                and story['storyId'] == row['storyId'] and story['emotion'] == row['emotion']
                and story['petType'] == row['petType'] and story['audioStorage'] == a
                and story['contentSha256'] == a['sourceContentSha256']
                and type(story['duration']) in (int, float)
                and story['duration'] == a['durationSeconds']
                and a['audioStatus'] == 'ready' and a['audioApproved'] is True)
    except (ValueError, KeyError, TypeError):
        return False


def cache_key(uid, row):
    validate_object(row)
    a = row['audioStorage']
    require(isinstance(uid, str) and uid and a['audioStatus'] == 'ready', 'invalid_cache_identity')
    # UID is never printed. The digest still belongs only in a private cache.
    return hashlib.sha256(json.dumps([uid, a['bucket'], a['objectPath'], a['generation'],
        a['audioSha256']], separators=(',', ':')).encode()).hexdigest()


def read_json(path):
    def unique(pairs):
        result = {}
        for key, value in pairs:
            require(key not in result, 'duplicate_json_key')
            result[key] = value
        return result
    return json.loads(Path(path).read_text(encoding='utf-8'), object_pairs_hook=unique)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--archive', type=Path, default=DEFAULT_ARCHIVE)
    parser.add_argument('--tts-config', type=Path, default=DEFAULT_CONFIG)
    parser.add_argument('--template', type=Path, default=TEMPLATE)
    args = parser.parse_args()
    try:
        plan = build_plan(read_json(args.archive), read_json(args.tts_config), read_json(args.template))
        print(json.dumps(dict(mode='planning_only', validated_objects=len(plan['objects']),
            upload_allowed=False, publication_allowed=False, cloud_requests=0,
            generated_audio=0, output_files_written=0,
            object_paths=[r['audioStorage']['objectPath'] for r in plan['objects']]), indent=2))
        return 0
    except (ValueError, OSError, KeyError, TypeError, AttributeError):
        print('FAIL: invalid audio storage plan. No cloud request or file write was made.')
        return 1


if __name__ == '__main__':
    raise SystemExit(main())
