"""Validate the Issue #45 review bundle and print a private registration plan."""
import argparse
from collections import Counter
import json
from pathlib import Path
import re

from prepare_story_review import ARCHIVE, final_inputs
from voicevox_story_audio import canonical, require, sha
from prepare_local_narrations import validate_envelope

PARTS = ('mp3_0', 'mp3_1', 'mp3_2', 'phonemes', 'envelope')
MAX_PART = 768 * 1024


def read_package_file(root, relative):
    path = root/relative
    resolved = path.resolve()
    base = root.resolve()
    require(not Path(relative).is_absolute() and '..' not in Path(relative).parts and
            resolved.is_relative_to(base) and resolved == base/relative, 'invalid_package_path')
    return path.read_bytes()


def split_mp3(mp3):
    width = (len(mp3)+2)//3
    parts = [(offset, mp3[offset:offset+width]) for offset in (0, width, width*2)]
    require(all(0 < len(part) <= MAX_PART for _,part in parts), 'media_part_out_of_range')
    return parts

def plan(root):
    archive, readings = final_inputs()
    records = {r['story_id']: r for r in archive['drafts']}
    manifest_path = root/'manifest.json'
    manifest = json.loads(manifest_path.read_text())
    require(manifest['schemaVersion'] == 'yorisoi-production-audio-review-v1' and
            manifest['sourceArchiveSha256'] == sha(ARCHIVE.read_bytes()),
            'wrong_source_archive')
    flags = dict(status='draft', isActive=False, humanApproved=False,
                 audioApproved=False, audioStatus='in_review', approvalStatus='draft')
    require(all(manifest.get(k) == v for k,v in flags.items()), 'not_unapproved_review')
    require(Counter(r['storyId'] for r in manifest['stories']) ==
            Counter(records.keys()), 'incomplete_story_set')
    checksums = []
    def read(relative):
        data = read_package_file(root, relative)
        checksums.append((relative, sha(data)))
        return data

    read('manifest.json')
    output = []
    for row in manifest['stories']:
        sid = row['storyId']
        record = records[sid]
        emotion, pet, revision = record['emotion']['key'], record['pet']['key'], record['revision']
        source_hash = record['content_sha256']
        build = row['configurationSha256']
        require(re.fullmatch('[0-9a-f]{64}', build) is not None and
                build == sha(canonical(row['encodingConfiguration'])), 'configuration_mismatch')
        require(all(row.get(k) == v for k,v in flags.items()) and
                row['revision'] == row['sourceRevision'] == revision and
                (row['emotion'], row['petType'], row['title']) == (emotion, pet, record['title']) and
                row['sourceContentSha256'] == source_hash and
                row['spokenTextSha256'] == sha(readings.get(sid,record['story_text']).encode()) and
                row['audioPath'] is None and row['audioUrl'] is None, 'story_mismatch')
        tag = f'r{revision:03d}'
        path = f'audio/ja-JP/{emotion}/{pet}/{sid}/{tag}/{build}/{sid}_{tag}'
        require(row['audioFile'] == path+'.mp3', 'bad_audio_reference')
        mp3 = read(row['audioFile'])
        require(len(mp3) == row['sizeBytes'] and sha(mp3) == row['audioSha256'] and
                mp3.startswith(b'\xff\xf3\xa4') and row['contentType'] == 'audio/mpeg',
                'bad_mp3_identity')
        require(type(row['decodedSamples']) is int and
                0 < row['decodedSamples'] < 24000*600 and
                row['durationSeconds'] == row['decodedSamples']/24000,
                'bad_audio_duration')
        payloads = []
        for offset, part in split_mp3(mp3):
            payloads.append((row['audioFile'], offset, part))
        for key, suffix in [('lipSync','.lipsync.json'),('speechEnvelope','.envelope.json')]:
            ref = row[key]
            require(ref['path'] == path+suffix, 'bad_sidecar_reference')
            raw = read(ref['path'])
            require(len(raw) == ref['sizeBytes'] and sha(raw) == ref['sha256'], 'bad_sidecar_hash')
            side = json.loads(raw)
            require((side['storyId'],side['revision'],side['audioSha256']) ==
                    (sid,revision,row['audioSha256']), 'bad_sidecar_identity')
            if key == 'lipSync':
                require(side['schemaVersion'] == 'yorisoi-phoneme-timeline-v1' and
                        side['sampleRateHz'] == 24000 and side['clock'] == 'gapless-decoded-pcm' and
                        side['petType'] == pet and side['decodedSamples'] == row['decodedSamples'] and
                        all(type(run[0]) is int and run[0]>0 and len(run)==3 for run in side['runs']) and
                        sum(run[0] for run in side['runs']) == row['decodedSamples'], 'bad_phoneme_clock')
            else:
                validate_envelope(side, dict(audioSha256=row['audioSha256'],
                                              durationSeconds=row['durationSeconds']))
            payloads.append((ref['path'], 0, raw))

        media = {}
        inputs = {}
        for name,(file,offset,data) in zip(PARTS,payloads):
            require(0 < len(data) <= MAX_PART, 'media_part_out_of_range')
            media[name] = dict(sha256=sha(data), sizeBytes=len(data))
            inputs[name] = dict(path=file, offset=offset)
        identity = f'{sid}_{tag}_{build}'
        delivery = dict(schemaVersion='yorisoi-firestore-media-v1', buildId=identity,
                        configurationSha256=build, audioSha256=row['audioSha256'],
                        sizeBytes=len(mp3), credit=row['credit'], parts=media)
        story = dict(storyId=sid, revision=revision, emotion=emotion, petType=pet,
                     title=record['title'], storyText=record['story_text'],
                     description=record['narrative']['event']+'。'+record['narrative']['choice']+'。',
                     language='ja-JP', audioPath=None, audioUrl=None, imageUrl=None,
                     duration=row['durationSeconds'], audioSourceRevision=revision,
                     displayOrder=record['display_order'], contentSha256=source_hash,
                     createdAt=record['generation']['generated_at'],
                     audioDelivery=delivery, humanApproved=False, approvalStatus='draft',
                     audioStatus='in_review', isActive=False)
        output.append(dict(buildId=identity, story=story, inputs=inputs))
    expected = ''.join(f'{digest}  {path}\n' for path,digest in sorted(checksums))
    require((root/'SHA256SUMS').read_text() == expected, 'package_checksum_listing_mismatch')
    return dict(schemaVersion='yorisoi-registration-plan-v1', stories=output)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('bundle', type=Path)
    args = parser.parse_args()
    print(json.dumps(plan(args.bundle), ensure_ascii=False))
