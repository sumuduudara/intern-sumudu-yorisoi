"""Bind complete debug audio to its exact spoken text. No synthesis/publication."""
import argparse
import hashlib
import json
import math
from pathlib import Path
from validate_tts_plan import DEFAULT_ARCHIVE, DEFAULT_CONFIG, validate_archive, require
from voicevox_story_audio import DEFAULT_OUTPUT, ROOT, PROFILES, canonical, sha, split_text, wav_info, write_json


def metadata(archive):
    return [dict(storyId=r['story_id'], revision=r['revision'], emotion=r['emotion']['key'],
                 petType=r['pet']['key'], title=r['title'], contentSha256=r['content_sha256'])
            for r in archive['drafts']]


def narration_catalog(archive):
    rows = metadata(archive)
    for row, record in zip(rows, archive['drafts']):
        row.update(storyText=record['story_text'],
                   description=record['narrative']['event']+'。'+record['narrative']['choice']+'。',
                   status='draft', humanApproved=False, audioApproved=False)
    return dict(schemaVersion='yorisoi-local-narrations-v1', status='draft',
                humanApproved=False, audioApproved=False, stories=rows)


def validate_envelope(envelope, info):
    """Match SpeechEnvelope.parse and additionally bind duration to the WAV."""
    require(isinstance(envelope, dict), 'envelope_mismatch')
    duration = envelope.get('durationMs')
    levels = envelope.get('levels')
    require(envelope.get('schemaVersion') == 'yorisoi-speech-envelope-v1' and
            envelope.get('audioSha256') == info['audioSha256'] and
            envelope.get('frameMs') == 40 and
            type(duration) is int and 0 < duration < 600000 and
            abs(duration / 1000 - info['durationSeconds']) < .001 and
            isinstance(levels, list) and len(levels) == (duration + 39) // 40 and
            all(type(v) in (int, float) and 0 <= v <= 1 and math.isfinite(v)
                for v in levels), 'envelope_mismatch')


def verify(root, archive, manifest, *, archive_path=DEFAULT_ARCHIVE, readings=None,
           profile_overrides=None):
    validate_archive(archive, json.loads(DEFAULT_CONFIG.read_text()))
    require(manifest.get('status') == 'draft' and manifest.get('humanApproved') is False and
            manifest.get('audioApproved') is False, 'not_debug_draft')
    entries = manifest.get('stories', [])
    require(len(entries) == 24 and not manifest.get('blocked') and
            len({e['storyId'] for e in entries}) == 24, 'incomplete_audio')
    records = {r['story_id']: r for r in archive['drafts']}
    profiles = json.loads(PROFILES.read_text())
    require(manifest['sourceArchiveSha256'] == sha(archive_path.read_bytes()), 'source_archive_mismatch')
    report = []
    for item in entries:
        record = records.get(item['storyId'])
        require(record is not None and item['revision'] == record['revision'] and
                item['contentSha256'] == record['content_sha256'] and
                item['title'] == record['title'] and item['emotion'] == record['emotion']['key'] and
                item['petType'] == record['pet']['key'] and item['status'] == 'draft' and
                item['humanApproved'] is False and item['audioApproved'] is False, 'audio_text_mismatch')
        tag = f"r{record['revision']:03d}"
        pet = record['pet']['key']
        selected = (profile_overrides or {}).get(pet, profiles)
        profile = selected['pets'][pet]
        require(item['voice'] == profile and item['settings'] == selected['settings'] and
                item['profileVersion'] == selected['profile_version'], 'voice_settings_mismatch')
        require('engine_version' not in selected or
                item['engineVersion'] == selected['engine_version'], 'engine_changed')
        identity = {k:item[k] for k in ['storyId','revision','contentSha256','engineVersion',
                    'profileVersion','voice','settings','chunkingVersion']}
        spoken = (readings or {}).get(item['storyId'], record['story_text'])
        if spoken != record['story_text']:
            identity['spokenTextSha256'] = sha(spoken.encode())
        require(item.get('spokenTextSha256') == identity.get('spokenTextSha256'), 'reading_mismatch')
        require(sha(canonical(identity)) == item['configurationSha256'], 'configuration_hash_mismatch')
        expected = f"{record['story_id']}/{tag}/{item['configurationSha256']}/{record['story_id']}_{tag}.wav"
        require(item['audioFile'] == expected, 'audio_path_mismatch')
        wav = (root/item['audioFile']).resolve()
        require(root.resolve() in wav.parents, 'audio_path_escape')
        queries = json.loads((wav.parent/'query.json').read_text())
        require(sha(canonical(queries)) == item['querySha256'] and
                len(queries) == len(split_text(spoken)), 'query_hash_mismatch')
        expected_settings = dict(selected['settings'], speedScale=profile['speedScale'])
        require(all(all(query.get(k) == v for k,v in expected_settings.items()) for query in queries),
                'synthesis_settings_mismatch')
        info = wav_info(wav.read_bytes())
        require(info['audioSha256'] == item['audioSha256'] and
                abs(info['durationSeconds'] - item['durationSeconds']) < .001, 'audio_integrity_mismatch')
        envelope = json.loads(wav.with_suffix('.envelope.json').read_text())
        validate_envelope(envelope, info)
        report.append(dict(storyId=item['storyId'], revision=item['revision'],
                           characterCount=record['character_count'], durationSeconds=item['durationSeconds'],
                           contentSha256=item['contentSha256'], audioSha256=item['audioSha256'],
                           durationGuidelineMet=120 <= item['durationSeconds'] <= 180))
    return report


def prepare(root, archive):
    require(ROOT != root.resolve() and ROOT not in root.resolve().parents, 'output_must_be_external')
    manifest = json.loads((root/'manifest.json').read_text())
    report = verify(root, archive, manifest)
    catalog = narration_catalog(archive)
    target = root/'narrations.json'
    if target.exists():
        require(json.loads(target.read_text()) == catalog, 'existing_narration_changed')
    else:
        write_json(target, catalog)
    write_json(root/'revision3_validation.json', dict(stories=report, status='draft',
               humanApproved=False, audioApproved=False, verification='hash_pcm_envelope_not_human_listening'))
    return report


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output', type=Path, default=DEFAULT_OUTPUT)
    args = parser.parse_args()
    archive = json.loads(DEFAULT_ARCHIVE.read_text())
    print(json.dumps({'verified': len(prepare(args.output, archive)), 'published': False}))
