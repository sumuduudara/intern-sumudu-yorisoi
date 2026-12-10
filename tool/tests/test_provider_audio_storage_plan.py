"""Metadata-only tests. Approved fixtures do not create or approve any content."""
import copy
import json
from pathlib import Path
import subprocess
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import validate_provider_audio_storage_plan as storage


class ProviderAudioStorageTests(unittest.TestCase):
    def setUp(self):
        self.archive = storage.v1.read_json(storage.v1.DEFAULT_ARCHIVE)
        self.config = storage.v1.read_json(storage.v1.DEFAULT_CONFIG)
        self.template = storage.v1.read_json(storage.TEMPLATE)
        self.plan = storage.build_plan(self.archive, self.config, self.template)

    def fixture(self, provider='supabase'):
        row = copy.deepcopy(self.plan['objects'][0])
        a = row['audioStorage']
        a.update(provider=provider, projectRef='a'*20 if provider == 'supabase' else 'test-project',
                 bucket='test-only.invalid', objectVersion='upload-test-001' if provider == 'supabase' else '1234567890123456789',
                 audioSha256='b'*64, sizeBytes=1024, durationSeconds=150, audioStatus='ready', audioApproved=True)
        story = dict(storyId=row['storyId'], emotion=row['emotion'], petType=row['petType'],
            revision=row['revision'], audioSourceRevision=row['revision'], language='ja-JP',
            isActive=True, humanApproved=True, approvalStatus='approved_text', audioStatus='ready',
            contentSha256=a['sourceContentSha256'], duration=150, audioStorage=copy.deepcopy(a))
        library = dict(publicationStatus='approved', language='ja-JP', schemaVersion='yorisoi-story-data-v1')
        return library, story, row

    def test_actual_24_remain_private_unapproved_and_inputs_unchanged(self):
        before = copy.deepcopy((self.archive, self.config, self.template))
        plan = storage.build_plan(self.archive, self.config, self.template)
        self.assertEqual(len(storage.validate_plan(plan)), 24)
        for row in plan['objects']:
            a = row['audioStorage']
            self.assertEqual(a['provider'], 'supabase')
            self.assertEqual(a['access'], 'private')
            self.assertEqual(a['audioStatus'], 'not_generated')
            self.assertIs(a['audioApproved'], False)
            self.assertIsNone(a['objectVersion'])
            self.assertIsNone(a['audioSha256'])
        self.assertEqual((self.archive, self.config, self.template), before)

    def test_legacy_ids_paths_hashes_and_revisions_preserved(self):
        old = storage.v1.build_plan(self.archive, self.config, storage.v1.read_json(storage.v1.TEMPLATE))
        for source, target in zip(old['objects'], self.plan['objects']):
            for key in ['storyId', 'emotion', 'petType', 'revision']:
                self.assertEqual(source[key], target[key])
            for key in ['objectPath', 'sourceContentSha256', 'configurationSha256', 'sourceRevision']:
                self.assertEqual(source['audioStorage'][key], target['audioStorage'][key])

    def test_both_providers_have_valid_private_plans(self):
        template = dict(self.template, provider='google_cloud_storage', projectRef='test-project')
        self.assertEqual(len(storage.validate_plan(storage.build_plan(self.archive, self.config, template))), 24)
        for provider in storage.PROVIDERS:
            storage.validate_object(self.fixture(provider)[2])

    def test_public_unknown_provider_urls_and_credentials_rejected(self):
        for key, value in [('access','public'), ('provider','http'), ('projectRef','https://example.invalid'),
                           ('bucket','https://example.invalid'), ('signedUrl','TEST-ONLY')]:
            row = copy.deepcopy(self.plan['objects'][0]); row['audioStorage'][key] = value
            with self.subTest(key=key), self.assertRaises(ValueError): storage.validate_object(row)

    def test_missing_and_extra_metadata_rejected(self):
        for key in self.plan['objects'][0]['audioStorage']:
            row = copy.deepcopy(self.plan['objects'][0]); del row['audioStorage'][key]
            with self.subTest(key=key), self.assertRaises(ValueError): storage.validate_object(row)
        row = copy.deepcopy(self.plan['objects'][0]); row['audioStorage']['generation'] = None
        with self.assertRaises(ValueError): storage.validate_object(row)

    def test_ready_requires_real_locator_and_complete_measured_shape(self):
        for provider in storage.PROVIDERS:
            for key in ['projectRef','bucket','audioSha256','objectVersion','sizeBytes','durationSeconds']:
                row = self.fixture(provider)[2]; row['audioStorage'][key] = None
                with self.subTest(provider=provider,key=key), self.assertRaises(ValueError): storage.validate_object(row)

    def test_opaque_supabase_version_is_not_a_gcs_generation_or_audio_hash(self):
        row = self.fixture()[2]
        storage.validate_object(row)
        for version in ['', '../x', 'x?token=TEST', 'x'*129, 1]:
            bad = copy.deepcopy(row); bad['audioStorage']['objectVersion'] = version
            with self.assertRaises(ValueError): storage.validate_object(bad)
        row['audioStorage']['provider'] = 'google_cloud_storage'; row['audioStorage']['projectRef'] = 'test-project'
        with self.assertRaises(ValueError): storage.validate_object(row)

    def test_plans_never_authorize_billing_upload_or_approval(self):
        for key,value in [('mode','upload'), ('billingAuthorized',True), ('access','public')]:
            plan = dict(self.plan); plan[key] = value
            with self.assertRaises(ValueError): storage.validate_plan(plan)
        plan = copy.deepcopy(self.plan); plan['objects'][0] = self.fixture()[2]
        with self.assertRaises(ValueError): storage.validate_plan(plan)

    def test_duplicate_and_cross_project_plan_records_rejected(self):
        plan = copy.deepcopy(self.plan); plan['objects'][1] = copy.deepcopy(plan['objects'][0])
        with self.assertRaises(ValueError): storage.validate_plan(plan)
        plan = copy.deepcopy(self.plan); plan['objects'][0]['audioStorage']['projectRef'] = 'a'*20
        with self.assertRaises(ValueError): storage.validate_plan(plan)

    def test_payload_size_mime_hash_revision_and_mapping_integrity(self):
        for key,value in [('sizeBytes', True), ('sizeBytes',storage.v1.MAX_BYTES+1), ('durationSeconds',float('nan')),
                          ('durationSeconds',600), ('contentType','audio/wav'), ('cacheControl','public'),
                          ('audioSha256','etag'), ('sourceRevision',999), ('objectPath','../story.mp3')]:
            row = self.fixture()[2]; row['audioStorage'][key] = value
            with self.subTest(key=key,value=value), self.assertRaises(ValueError): storage.validate_object(row)
        row = self.fixture()[2]; row['petType'] = 'dog'
        with self.assertRaises(ValueError): storage.validate_object(row)

    def test_authenticated_get_only_and_all_publication_gates(self):
        library, story, row = self.fixture()
        self.assertTrue(storage.can_read(True,'get',library,story,row))
        for operation in ['list','upload','delete','sign']:
            self.assertFalse(storage.can_read(True,operation,library,story,row))
        self.assertFalse(storage.can_read(False,'get',library,story,row))
        for key,value in [('isActive',False),('humanApproved',False),('approvalStatus','draft'),
                          ('audioStatus','in_review'),('audioSourceRevision',999),('contentSha256','c'*64),
                          ('revision',True),('duration',151),('storyId','other_dolphin_001')]:
            bad = copy.deepcopy(story); bad[key] = value
            with self.subTest(key=key): self.assertFalse(storage.can_read(True,'get',library,bad,row))
        for key,value in [('publicationStatus','draft'),('language','en'),('schemaVersion','unknown')]:
            bad = dict(library); bad[key] = value
            self.assertFalse(storage.can_read(True,'get',bad,story,row))
        self.assertFalse(storage.can_read(True,'get',{},story,row))

    def test_cache_separates_provider_project_user_version_and_integrity(self):
        row = self.fixture()[2]; key = storage.cache_key('TEST-UID',row)
        self.assertNotEqual(key,storage.cache_key('OTHER-UID',row))
        for field,value in [('projectRef','b'*20),('objectVersion','test-version-2'),('audioSha256','c'*64),('bucket','other.invalid')]:
            other = copy.deepcopy(row); other['audioStorage'][field] = value
            self.assertNotEqual(key,storage.cache_key('TEST-UID',other))
        self.assertNotEqual(key,storage.cache_key('TEST-UID',self.fixture('google_cloud_storage')[2]))
        with self.assertRaises(ValueError): storage.cache_key('TEST-UID',self.plan['objects'][0])

    def test_migration_preserves_bytes_identity_and_requires_new_review(self):
        source = self.fixture()[2]; target = self.fixture('google_cloud_storage')[2]
        target['audioStorage'].update(audioStatus='in_review',audioApproved=False)
        before = copy.deepcopy((source,target))
        self.assertTrue(storage.validate_migration(source,target))
        self.assertEqual((source,target),before)
        for field,value in [('audioSha256','c'*64),('sourceContentSha256','c'*64),('sizeBytes',1025),
                            ('configurationSha256','d'*64),('audioStatus','ready'),('objectVersion',None)]:
            bad = copy.deepcopy(target); bad['audioStorage'][field] = value
            if field == 'audioStatus': bad['audioStorage']['audioApproved'] = True
            with self.subTest(field=field), self.assertRaises(ValueError): storage.validate_migration(source,bad)

    def test_cli_real_archive_no_requests_no_writes(self):
        result = subprocess.run([sys.executable,'-B',str(storage.v1.ROOT/'tool/validate_provider_audio_storage_plan.py')],
                                capture_output=True,text=True)
        self.assertEqual(result.returncode,0,result.stderr)
        output = json.loads(result.stdout)
        self.assertEqual(output['validated_objects'],24)
        self.assertEqual(output['provider'],'supabase')
        for field in ['cloud_requests','output_files_written','generated_audio']: self.assertEqual(output[field],0)
        self.assertIs(output['upload_allowed'],False)
        self.assertIs(output['publication_allowed'],False)


if __name__ == '__main__':
    unittest.main()
