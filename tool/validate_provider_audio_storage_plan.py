"""Issue #14 provider-neutral planning oracle. No network, cloud SDK or file writes.

This validates proposed metadata only, not JWTs, RLS, media bytes or publication.
The original Google v1 planner remains unchanged.
"""
import argparse
import copy
import hashlib
import json
import math
import re
from pathlib import Path

import validate_audio_storage_plan as v1

TEMPLATE = v1.ROOT / 'docs/audio_storage_supabase_plan_template.json'
PROVIDERS = {'supabase', 'google_cloud_storage'}
LOCATOR_KEYS = {'provider', 'projectRef', 'access', 'objectVersion'}


def valid_project(provider, value):
    if not isinstance(value, str):
        return False
    if provider == 'supabase':
        return re.fullmatch(r'[a-z]{20}', value) is not None
    return re.fullmatch(r'[a-z][a-z0-9-]{4,28}[a-z0-9]', value) is not None


def validate_object(row):
    """Reuse v1 content/publication checks; map only a real GCS generation.

For Supabase, a bounded opaque objectVersion is a deployment manifest identity,
not a made-up GCS generation or a claim that an ETag is SHA-256.
"""
    v1.require(isinstance(row, dict) and isinstance(row.get('audioStorage'), dict),
               'invalid_object_record')
    a = row['audioStorage']
    keys = {'schemaVersion', 'provider', 'projectRef', 'bucket', 'access', 'objectPath',
            'revisionTag', 'sourceRevision', 'sourceContentSha256', 'configurationSha256',
            'audioSha256', 'objectVersion', 'sizeBytes', 'durationSeconds', 'contentType',
            'cacheControl', 'audioStatus', 'audioApproved'}
    v1.require(set(a) == keys, 'invalid_audio_storage_fields')
    v1.require(a.get('schemaVersion') == 'yorisoi-audio-object-v2'
               and a.get('provider') in PROVIDERS and a.get('access') == 'private',
               'invalid_provider_or_access')
    provider = a['provider']
    v1.require(a.get('projectRef') is None or valid_project(provider, a['projectRef']),
               'invalid_project_ref')
    # Let the legacy validator reject extra/missing fields and all shared errors.
    legacy = copy.deepcopy(row)
    converted = legacy['audioStorage']
    for key in LOCATOR_KEYS:
        v1.require(key in converted, 'missing_locator_field')
        converted.pop(key)
    converted['schemaVersion'] = 'yorisoi-audio-object-v1'
    version = a['objectVersion']
    if provider == 'google_cloud_storage':
        converted['generation'] = version
    else:
        v1.require(version is None or (isinstance(version, str) and
                   re.fullmatch(r'[A-Za-z0-9][A-Za-z0-9._-]{0,127}', version)),
                   'invalid_object_version')
        # Run shared validation without pretending a Supabase version is GCS.
        # v1's generation validator is provider-specific; validate metadata via
        # a not-generated copy, then explicitly validate the measured payload.
        payload = [a.get(k) for k in ['audioSha256', 'sizeBytes', 'durationSeconds']]
        has_payload = any(v is not None for v in payload) or version is not None
        status = a.get('audioStatus')
        approved = a.get('audioApproved')
        v1.require(status in {'not_generated', 'in_review', 'ready', 'rejected'}
                   and type(approved) is bool and approved == (status == 'ready'),
                   'invalid_audio_status')
        if status == 'not_generated':
            v1.require(not has_payload, 'unproduced_audio_has_metadata')
        elif status == 'ready' or has_payload:
            v1.require(v1.is_hash(a.get('audioSha256')) and version is not None,
                       'missing_audio_identity')
            v1.require(type(a.get('sizeBytes')) is int and
                       0 < a['sizeBytes'] <= v1.MAX_BYTES, 'invalid_size')
            duration = a.get('durationSeconds')
            v1.require(type(duration) in (int, float) and math.isfinite(duration)
                       and 0 < duration < 600, 'invalid_duration')
        converted.update(generation=None, audioSha256=None, sizeBytes=None,
                         durationSeconds=None, audioStatus='not_generated', audioApproved=False)
    path = v1.validate_object(legacy)
    if a['audioStatus'] == 'ready':
        v1.require(valid_project(provider, a['projectRef']) and v1.is_bucket(a['bucket']),
                   'ready_locator_missing')
    return path


def validate_plan(plan):
    fields = {'schemaVersion', 'mode', 'billingAuthorized', 'provider', 'projectRef',
              'bucket', 'access', 'sourceArchiveCanonicalSha256', 'objects'}
    v1.require(isinstance(plan, dict) and set(plan) == fields, 'invalid_plan_schema')
    v1.require(plan['schemaVersion'] == 'yorisoi-audio-storage-plan-v2'
               and plan['mode'] == 'planning_only' and plan['billingAuthorized'] is False,
               'planning_only_required')
    v1.require(plan['provider'] in PROVIDERS and plan['access'] == 'private', 'private_provider_required')
    v1.require(plan['projectRef'] is None or valid_project(plan['provider'], plan['projectRef']), 'invalid_project_ref')
    v1.require(plan['bucket'] is None or v1.is_bucket(plan['bucket']), 'invalid_bucket')
    v1.require(plan['sourceArchiveCanonicalSha256'] is None or
               v1.is_hash(plan['sourceArchiveCanonicalSha256']), 'invalid_archive_hash')
    rows = plan['objects']
    v1.require(isinstance(rows, list) and len(rows) <= 24, 'invalid_objects')
    ids, paths = set(), set()
    for row in rows:
        path = validate_object(row)
        a = row['audioStorage']
        v1.require(row['storyId'] not in ids and path not in paths, 'duplicate_story_or_path')
        v1.require(all(a[k] == plan[k] for k in ['provider', 'projectRef', 'bucket', 'access']),
                   'locator_mismatch')
        v1.require(a['audioStatus'] == 'not_generated' and a['audioApproved'] is False,
                   'plan_cannot_approve_audio')
        ids.add(row['storyId']); paths.add(path)
    return paths


def build_plan(archive, tts_config, template):
    validate_plan(template)
    v1.require(template['objects'] == [], 'template_must_be_empty')
    old_template = v1.read_json(v1.TEMPLATE)
    old_template['bucket'] = template['bucket']
    old = v1.build_plan(archive, tts_config, old_template)
    for row in old['objects']:
        a = row['audioStorage']
        a.pop('generation')
        a.update(schemaVersion='yorisoi-audio-object-v2', provider=template['provider'],
                 projectRef=template['projectRef'], access='private', objectVersion=None)
    plan = dict(template, objects=old['objects'],
                sourceArchiveCanonicalSha256=old['sourceArchiveCanonicalSha256'])
    validate_plan(plan)
    return plan


def can_read(authenticated, operation, library, story, row):
    """Broker policy oracle ONLY. JWT and live Firestore reads are not implemented."""
    try:
        validate_object(row)
        a = row['audioStorage']
        return (authenticated is True and operation == 'get'
                and library['publicationStatus'] == 'approved'
                and library['schemaVersion'] == 'yorisoi-story-data-v1' and library['language'] == 'ja-JP'
                and story['isActive'] is True and story['humanApproved'] is True
                and story['approvalStatus'] == 'approved_text' and story['audioStatus'] == 'ready'
                and story['language'] == 'ja-JP'
                and type(story['revision']) is int and story['revision'] == row['revision']
                and type(story['audioSourceRevision']) is int and story['audioSourceRevision'] == row['revision']
                and all(story[k] == row[k] for k in ['storyId', 'emotion', 'petType'])
                and story['audioStorage'] == a and story['contentSha256'] == a['sourceContentSha256']
                and type(story['duration']) in (int, float) and story['duration'] == a['durationSeconds']
                and a['audioStatus'] == 'ready' and a['audioApproved'] is True)
    except (ValueError, KeyError, TypeError):
        return False


def cache_key(uid, row):
    validate_object(row)
    a = row['audioStorage']
    v1.require(isinstance(uid, str) and uid and a['audioStatus'] == 'ready', 'invalid_cache_identity')
    return hashlib.sha256(json.dumps([uid] + [a[k] for k in
        ['provider', 'projectRef', 'bucket', 'objectPath', 'objectVersion', 'audioSha256']],
        separators=(',', ':')).encode()).hexdigest()


def validate_migration(source, target):
    """Validate proposed copied bytes/identity; never grants destination approval."""
    validate_object(source); validate_object(target)
    a, b = source['audioStorage'], target['audioStorage']
    v1.require(a['provider'] == 'supabase' and b['provider'] == 'google_cloud_storage', 'invalid_migration_direction')
    v1.require(a['audioStatus'] == 'ready' and a['audioApproved'] is True
               and b['audioStatus'] == 'in_review' and b['audioApproved'] is False,
               'migration_requires_destination_review')
    v1.require(valid_project(b['provider'], b['projectRef']) and v1.is_bucket(b['bucket']), 'target_locator_missing')
    v1.require(all(source[k] == target[k] for k in ['storyId', 'emotion', 'petType', 'revision']), 'story_identity_changed')
    stable = ['objectPath', 'revisionTag', 'sourceRevision', 'sourceContentSha256',
              'configurationSha256', 'audioSha256', 'sizeBytes', 'durationSeconds', 'contentType', 'cacheControl', 'access']
    v1.require(all(a[k] == b[k] for k in stable), 'audio_identity_changed')
    return True


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--archive', type=Path, default=v1.DEFAULT_ARCHIVE)
    parser.add_argument('--tts-config', type=Path, default=v1.DEFAULT_CONFIG)
    parser.add_argument('--template', type=Path, default=TEMPLATE)
    args = parser.parse_args()
    try:
        plan = build_plan(v1.read_json(args.archive), v1.read_json(args.tts_config), v1.read_json(args.template))
        print(json.dumps(dict(mode=plan['mode'], provider=plan['provider'], access=plan['access'],
            validated_objects=len(plan['objects']), cloud_requests=0, output_files_written=0,
            generated_audio=0, upload_allowed=False, publication_allowed=False), indent=2))
        return 0
    except (ValueError, OSError, KeyError, TypeError, AttributeError):
        print('FAIL: invalid provider audio plan. No cloud request or file write was made.')
        return 1


if __name__ == '__main__':
    raise SystemExit(main())
