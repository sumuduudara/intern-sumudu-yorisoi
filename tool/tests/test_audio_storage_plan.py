"""Offline Issue #14 contracts; approved fixtures are TEST ONLY, never uploads."""
import copy
from collections import Counter
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import validate_audio_storage_plan as storage


class AudioStoragePlanTests(unittest.TestCase):
    def setUp(self):
        self.archive = storage.read_json(storage.DEFAULT_ARCHIVE)
        self.config = storage.read_json(storage.DEFAULT_CONFIG)
        self.template = storage.read_json(storage.TEMPLATE)
        self.plan = storage.build_plan(self.archive, self.config, self.template)

    def ready_fixture(self):
        # Only policy metadata. No real story/audio is approved, created or saved.
        row = copy.deepcopy(self.plan['objects'][0])
        a = row['audioStorage']
        a.update(bucket='test-only.invalid', audioSha256='a' * 64,
                 generation='1234567890123456789', sizeBytes=1024,
                 durationSeconds=150, audioStatus='ready', audioApproved=True)
        story = dict(storyId=row['storyId'], revision=row['revision'], emotion=row['emotion'],
                     petType=row['petType'], language='ja-JP', isActive=True,
                     humanApproved=True, approvalStatus='approved_text', audioStatus='ready',
                     audioSourceRevision=row['revision'], duration=150, contentSha256=a['sourceContentSha256'],
                     audioStorage=copy.deepcopy(a))
        library = dict(schemaVersion='yorisoi-story-data-v1', language='ja-JP', publicationStatus='approved')
        return library, story, row

    def test_actual_24_drafts_plan_three_per_emotion_without_approval_or_mutation(self):
        original = copy.deepcopy((self.archive, self.config, self.template))
        result = storage.build_plan(self.archive, self.config, self.template)
        self.assertEqual(len(storage.validate_plan(result)), 24)
        self.assertEqual(Counter(r['emotion'] for r in result['objects']), Counter({e:3 for e in storage.MAPPING}))
        for row in result['objects']:
            self.assertFalse(row['audioStorage']['audioApproved'])
            self.assertEqual(row['audioStorage']['audioStatus'], 'not_generated')
            self.assertIsNone(row['audioStorage']['audioSha256'])
        self.assertEqual((self.archive, self.config, self.template), original)

    def test_template_is_empty_and_cannot_authorize_billing_or_publish(self):
        self.assertEqual(storage.validate_plan(self.template), set())
        self.assertIsNone(self.template['bucket'])
        for field, value in [('mode','execute'), ('billingAuthorized',True)]:
            bad = copy.deepcopy(self.template); bad[field] = value
            with self.assertRaises(ValueError): storage.validate_plan(bad)

    def test_paths_preserve_issue13_names_and_existing_gaps(self):
        ids = {r['storyId'] for r in self.plan['objects']}
        self.assertIn('lonely_cat_004', ids)
        self.assertIn('other_dolphin_005', ids)
        for row in self.plan['objects']:
            expected = f"{row['storyId']}_r{row['revision']:03d}.mp3"
            self.assertEqual(Path(row['audioStorage']['objectPath']).name, expected)

    def test_revision_and_configuration_change_path_without_overwriting_identity(self):
        args = ('sad', 'cat', 'sad_cat_001')
        one = storage.object_path(*args, 2, 'a' * 64)
        self.assertNotEqual(one, storage.object_path(*args, 3, 'a' * 64))
        self.assertNotEqual(one, storage.object_path(*args, 2, 'b' * 64))
        self.assertEqual(one, storage.object_path(*args, 2, 'a' * 64))

    def test_all_eight_mappings_and_revision_padding(self):
        for emotion, pet in storage.MAPPING.items():
            self.assertIn(f'/{emotion}/{pet}/', storage.object_path(emotion, pet, f'{emotion}_{pet}_001', 1000, 'a' * 64))
        for args in [('sad','dog','sad_dog_001',2,'a'*64), ('other','dolphin','other_dolphin_000',2,'a'*64),
                     ('happy','dog','happy_dog_001',True,'a'*64), ('happy','dog','happy_dog_001',0,'a'*64)]:
            with self.assertRaises(ValueError): storage.object_path(*args)

    def test_traversal_urls_tokens_wav_and_unversioned_paths_rejected(self):
        for path in ['../audio.mp3', 'gs://test-only.invalid/audio.mp3', 'https://example.invalid/audio.mp3?token=TEST',
                     'audio/sad_cat_001.mp3', 'assets/audio/sad_cat_001_r002.mp3',
                     self.plan['objects'][0]['audioStorage']['objectPath'].replace('.mp3','.wav')]:
            bad = copy.deepcopy(self.plan['objects'][0]); bad['audioStorage']['objectPath'] = path
            with self.assertRaises(ValueError): storage.validate_object(bad)

    def test_duplicate_ids_and_paths_rejected(self):
        bad = copy.deepcopy(self.plan); bad['objects'][1] = copy.deepcopy(bad['objects'][0])
        with self.assertRaises(ValueError): storage.validate_plan(bad)

    def test_bucket_urls_mismatch_and_public_cache_are_rejected(self):
        for bucket in ['gs://test-only.invalid','https://example.invalid','127.0.0.1','a..b','UPPER.invalid']:
            bad=copy.deepcopy(self.plan['objects'][0]);bad['audioStorage']['bucket']=bucket
            with self.assertRaises(ValueError):storage.validate_object(bad)
        for key,value in [('cacheControl','public, max-age=31536000'),('contentType','audio/wav')]:
            bad=copy.deepcopy(self.plan['objects'][0]);bad['audioStorage'][key]=value
            with self.assertRaises(ValueError):storage.validate_object(bad)
        bad=copy.deepcopy(self.plan);bad['bucket']='test-only.invalid'
        with self.assertRaises(ValueError):storage.validate_plan(bad)

    def test_ready_requires_real_metadata_shape_but_is_never_a_planning_approval(self):
        _,_,row=self.ready_fixture()
        storage.validate_object(row)
        for key in ['bucket','audioSha256','generation','sizeBytes','durationSeconds']:
            bad=copy.deepcopy(row);bad['audioStorage'][key]=None
            with self.assertRaises(ValueError):storage.validate_object(bad)
        bad=copy.deepcopy(self.plan);bad['bucket']='test-only.invalid';bad['objects']=[row]
        with self.assertRaises(ValueError):storage.validate_plan(bad)

    def test_size_duration_generation_and_revision_validation(self):
        _,_,row=self.ready_fixture()
        for key,value in [('sizeBytes',0),('sizeBytes',True),('sizeBytes',storage.MAX_BYTES+1),
                          ('durationSeconds',float('nan')),('durationSeconds',True),('durationSeconds',600),
                          ('generation',123),('generation','0'),('generation','1?token=TEST'),
                          ('sourceRevision',1),('revisionTag','r003'),('audioSha256','bad')]:
            bad=copy.deepcopy(row);bad['audioStorage'][key]=value
            with self.assertRaises(ValueError):storage.validate_object(bad)

    def test_only_authenticated_get_of_fully_released_story_is_allowed_by_oracle(self):
        library,story,row=self.ready_fixture()
        self.assertTrue(storage.can_read(True,'get',library,story,row))
        for authenticated in [False,None,'true']:
            self.assertFalse(storage.can_read(authenticated,'get',library,story,row))
        for op in ['list','create','update','delete']:
            self.assertFalse(storage.can_read(True,op,library,story,row))

    def test_draft_library_missing_documents_and_wrong_schema_are_denied(self):
        library,story,row=self.ready_fixture()
        for key,value in [('publicationStatus','draft'),('language','en-US'),('schemaVersion','unknown')]:
            bad=dict(library);bad[key]=value
            self.assertFalse(storage.can_read(True,'get',bad,story,row))
        self.assertFalse(storage.can_read(True,'get',None,story,row))
        self.assertFalse(storage.can_read(True,'get',library,None,row))

    def test_each_publication_gate_and_source_binding_is_required(self):
        library,story,row=self.ready_fixture()
        for key,value in [('isActive',False),('humanApproved',False),('approvalStatus','draft'),
                          ('audioStatus','in_review'),('revision',3),('audioSourceRevision',1),
                          ('audioSourceRevision',True),('duration',149),
                          ('contentSha256','b'*64),('storyId','sad_cat_002'),('emotion','lonely'),('petType','dog')]:
            bad=copy.deepcopy(story);bad[key]=value
            self.assertFalse(storage.can_read(True,'get',library,bad,row),key)
        changed=copy.deepcopy(row);changed['audioStorage']['audioSha256']='b'*64
        self.assertFalse(storage.can_read(True,'get',library,story,changed))

    def test_cache_keys_change_with_user_revision_configuration_generation_or_hash(self):
        _,_,row=self.ready_fixture();key=storage.cache_key('test-user-a',row)
        self.assertNotIn('test-user',key)
        self.assertNotEqual(key,storage.cache_key('test-user-b',row))
        for field,value in [('generation','1234567890123456790'),('audioSha256','b'*64)]:
            changed=copy.deepcopy(row);changed['audioStorage'][field]=value
            self.assertNotEqual(key,storage.cache_key('test-user-a',changed))
        changed=copy.deepcopy(row);changed['revision']=3
        changed['audioStorage'].update(sourceRevision=3,revisionTag='r003',objectPath=storage.object_path(
            changed['emotion'],changed['petType'],changed['storyId'],3,changed['audioStorage']['configurationSha256']))
        self.assertNotEqual(key,storage.cache_key('test-user-a',changed))

    def test_cli_real_drafts_is_non_writing_non_network_plan(self):
        command=[sys.executable,'-B',str(storage.ROOT/'tool/validate_audio_storage_plan.py')]
        result=subprocess.run(command,capture_output=True,text=True,check=True)
        output=json.loads(result.stdout)
        self.assertEqual(output['validated_objects'],24)
        self.assertEqual(output['cloud_requests'],0)
        self.assertEqual(output['output_files_written'],0)
        self.assertEqual(output['generated_audio'],0)
        self.assertFalse(output['upload_allowed'])
        self.assertFalse(output['publication_allowed'])

    def test_invalid_cli_and_duplicate_json_do_not_echo_untrusted_data(self):
        with tempfile.TemporaryDirectory() as folder:
            path=Path(folder)/'invalid.json';path.write_text('{"secret":"DO_NOT_ECHO","secret":"TEST"}')
            result=subprocess.run([sys.executable,'-B',str(storage.ROOT/'tool/validate_audio_storage_plan.py'),
                '--template',str(path)],capture_output=True,text=True)
            self.assertNotEqual(result.returncode,0)
            self.assertNotIn('DO_NOT_ECHO',result.stdout+result.stderr)


if __name__=='__main__':unittest.main()
