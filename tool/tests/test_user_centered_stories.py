"""Issue #16 editorial invariants. These are NOT human content approval."""
import copy
import difflib
import hashlib
import json
from pathlib import Path
import re
import sys
import unittest
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import validate_tts_plan as tts
from prepare_local_narrations import metadata, narration_catalog


class UserCenteredStoriesTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.archive = json.loads(tts.DEFAULT_ARCHIVE.read_text())
        cls.config = json.loads(tts.DEFAULT_CONFIG.read_text())
        cls.old = json.loads((tts.ROOT/'content/story_draft_candidates/yorisoi_24_story_draft_candidates_corrected_2026-11-14.json').read_text())

    def test_review_revises_only_edited_manuscripts_and_keeps_readings_separate(self):
        from prepare_story_review import ARCHIVE, READINGS, reading
        review = json.loads(ARCHIVE.read_text())
        self.assertEqual(len(tts.validate_archive(review, self.config)), 24)
        edits, regenerated = set(), set()
        for original, row in zip(self.archive['drafts'], review['drafts']):
            sid = row['story_id']
            for field in ('story_id', 'title', 'emotion', 'pet', 'generation'):
                self.assertEqual(row[field], original[field])
            if row['story_text'] != original['story_text']:
                edits.add(sid)
                self.assertEqual(row['revision'], 4)
                self.assertEqual(row['editorial']['source_content_sha256'], original['content_sha256'])
            else:
                self.assertEqual(row, original)
            spoken = reading(row)
            self.assertEqual(spoken != row['story_text'], sid in READINGS)
            for source, replacement in READINGS.get(sid, {}).items():
                self.assertNotIn(source, spoken)
                self.assertIn(replacement, spoken)
            if spoken != original['story_text']:
                regenerated.add(sid)
        self.assertEqual(len(edits), 5)
        self.assertEqual(len(regenerated), 14)

    def test_final_dog_profile_reproduces_only_dog_settings(self):
        from prepare_story_review import final_dog_profiles
        from voicevox_story_audio import load_inputs
        _, original = load_inputs()
        dog = final_dog_profiles()
        self.assertEqual(set(dog['pets']), {'dog'})
        self.assertEqual(dog['engine_version'], '0.26.2')
        voice = dog['pets']['dog']
        self.assertEqual((voice['style_id'], voice['credit'], voice['speedScale']),
                         (52, 'VOICEVOX:雀松朱司', .9521))
        self.assertEqual(dog['settings'], {
            'speedScale': .9521, 'pitchScale': 0.0, 'intonationScale': 1.05,
            'volumeScale': .78, 'pauseLengthScale': 1.0, 'prePhonemeLength': .06,
            'postPhonemeLength': .09, 'outputSamplingRate': 24000, 'outputStereo': False,
        })
        self.assertEqual(original['pets']['dog']['style_id'], 51)

    def test_exact_24_ids_mapping_and_revision_history(self):
        self.assertEqual(len(tts.validate_archive(self.archive, self.config)), 24)
        previous = {r['story_id']: r for r in self.old['drafts']}
        self.assertEqual(set(previous), {r['story_id'] for r in self.archive['drafts']})
        for row in self.archive['drafts']:
            with self.subTest(story=row['story_id']):
                original = previous[row['story_id']]
                self.assertEqual(row['revision'], 3)
                self.assertEqual(original['revision'], 2)
                self.assertEqual((row['emotion'], row['pet']), (original['emotion'], original['pet']))
                self.assertEqual(row['editorial']['source_content_sha256'], original['content_sha256'])
                self.assertEqual(row['generation'], original['generation'])
                self.assertNotEqual(row['content_sha256'], original['content_sha256'])

    def test_complete_spoken_content_and_unapproved_provenance(self):
        for row in self.archive['drafts']:
            body = row['story_text']; n = row['narrative']
            with self.subTest(story=row['story_id']):
                self.assertEqual(row['character_count'], len(re.sub(r'\s', '', body)))
                self.assertEqual(row['content_sha256'], hashlib.sha256(body.encode()).hexdigest())
                self.assertTrue(600 <= row['character_count'] <= 900)
                self.assertTrue(body.startswith(n['welcome']) and body.endswith(n['closing']))
                self.assertIn('ありがとう', n['closing'])
                self.assertEqual(n['protagonist'], 'user')
                self.assertTrue(all(n[k] for k in ['setting','event','choice','outcome']))
                self.assertFalse(row['human_approved'])
                self.assertEqual(row['status'], 'draft')
                self.assertTrue(row['editorial']['human_review_required'])
                self.assertFalse(any(v is True for k,v in row['review'].items() if k.endswith('_checked')))
                self.assertIsNone(row['approval']['approved_content_sha256'])
                self.assertEqual(row['audio_handoff']['status'], 'not_generated')

    def test_six_distinct_plots_per_pet_not_just_titles(self):
        for i, a in enumerate(self.archive['drafts']):
            for b in self.archive['drafts'][i+1:]:
                if a['pet'] != b['pet']: continue
                for field in ['event','choice','outcome']:
                    self.assertNotEqual(a['narrative'][field], b['narrative'][field])
                main_a='\n\n'.join(a['story_text'].split('\n\n')[1:-1])
                main_b='\n\n'.join(b['story_text'].split('\n\n')[1:-1])
                self.assertLess(difflib.SequenceMatcher(None, main_a, main_b, autojunk=False).ratio(), .55)

    def test_role_hash_boundary_and_approval_tampering_rejected(self):
        for change in [lambda r:r['narrative'].update(protagonist='pet'),
                       lambda r:r['narrative'].update(closing='未収録の終わり'),
                       lambda r:r.update(content_sha256='a'*64),
                       lambda r:r.update(human_approved=True),
                       lambda r:r['audio_handoff'].update(source_revision=2)]:
            row=copy.deepcopy(self.archive['drafts'][0]);change(row)
            with self.assertRaises(ValueError):tts.plan_record(row,self.config)

    def test_metadata_is_not_a_hidden_published_catalog(self):
        catalog=narration_catalog(self.archive)
        self.assertFalse(catalog['humanApproved']);self.assertFalse(catalog['audioApproved'])
        for index,row in zip(metadata(self.archive),catalog['stories']):
            self.assertEqual(index['contentSha256'],hashlib.sha256(row['storyText'].encode()).hexdigest())
            self.assertNotIn('storyText', index)
            self.assertFalse(row['humanApproved']);self.assertEqual(row['status'],'draft')

    def test_envelope_parser_contract(self):
        from prepare_local_narrations import validate_envelope
        info = dict(audioSha256='a'*64, durationSeconds=.081)
        valid = dict(schemaVersion='yorisoi-speech-envelope-v1', audioSha256=info['audioSha256'],
                     durationMs=81, frameMs=40, levels=[0, .5, 1])
        validate_envelope(valid, info)
        for change in [dict(schemaVersion='v2'), dict(frameMs=20), dict(durationMs=81.0),
                       dict(durationMs=True), dict(durationMs=83), dict(levels='123'),
                       dict(levels=[0, 1]), dict(levels=[0]*4),
                       *(dict(levels=[0, v, 1]) for v in
                         [True, False, None, '0', -.01, 1.01, float('nan'), float('inf'), -float('inf')])]:
            with self.subTest(change=change), self.assertRaises(ValueError):
                validate_envelope(dict(valid, **change), info)
        for duration in [0, -1, 600000]:
            with self.subTest(duration=duration), self.assertRaises(ValueError):
                validate_envelope(dict(valid, durationMs=duration, levels=[0]*((duration+39)//40)),
                                  dict(info, durationSeconds=duration/1000))

    def test_complete_fake_bundle_validation_rejects_configuration_audio_and_envelope_tampering(self):
        import tempfile
        from unittest.mock import patch
        import voicevox_story_audio as vox
        from build_cat_speech_envelopes import build
        from prepare_local_narrations import verify
        from test_voicevox_story_audio import FakeEngine
        class ConfiguredFake(FakeEngine):
            def synthesize(self, text, profile, settings):
                data,_=super().synthesize(text,profile,settings)
                return data,[dict(settings,speedScale=profile['speedScale']) for _ in vox.split_text(text)]
        profiles=json.loads(vox.PROFILES.read_text())
        with tempfile.TemporaryDirectory() as folder:
            root=Path(folder)
            with patch.object(vox.time,'sleep',lambda _:None):
                manifest=vox.generate(root,ConfiguredFake(),self.archive,profiles)
            build(root,('cat','rabbit','dog','dolphin'))
            self.assertEqual(len(verify(root,self.archive,manifest)),24)
            from prepare_story_review import final_dog_profiles
            dogs = {**self.archive,
                    'drafts': [r for r in self.archive['drafts'] if r['pet']['key'] == 'dog']}
            final_dog = final_dog_profiles()

            class FinalDogFake(ConfiguredFake):
                def metadata(self):
                    voice = final_dog['pets']['dog']
                    return '0.26.2', [{'speaker_uuid': voice['speaker_uuid'],
                                       'styles': [{'id': voice['style_id']}]}]

            with patch.object(vox.time, 'sleep', lambda _: None):
                dog_manifest = vox.generate(root, FinalDogFake(), dogs, final_dog)
            mixed = {**manifest, 'stories': [
                *[r for r in manifest['stories'] if r['petType'] != 'dog'],
                *dog_manifest['stories'],
            ]}
            vox.write_json(root/'manifest.json', mixed)
            build(root, ('dog',))
            overrides = {'dog': final_dog}
            self.assertEqual(len(verify(root, self.archive, mixed, profile_overrides=overrides)), 24)
            with self.assertRaisesRegex(ValueError, 'voice_settings_mismatch'):
                verify(root, self.archive, mixed)
            dog_manifest['stories'][0]['engineVersion'] = '0.0.0'
            with self.assertRaisesRegex(ValueError, 'engine_changed'):
                verify(root, self.archive, mixed, profile_overrides=overrides)
            for key in ['configurationSha256','audioSha256','querySha256']:
                bad=copy.deepcopy(manifest);bad['stories'][0][key]='f'*64
                with self.assertRaises(ValueError):verify(root,self.archive,bad)
            with self.assertRaisesRegex(ValueError, 'reading_mismatch'):
                verify(root, self.archive, manifest, readings={'sad_cat_001': '別の読み'})
            envelope=(root/manifest['stories'][0]['audioFile']).with_suffix('.envelope.json')
            value=json.loads(envelope.read_text());value['audioSha256']='f'*64
            envelope.write_text(json.dumps(value))
            with self.assertRaises(ValueError):verify(root,self.archive,manifest)


if __name__=='__main__': unittest.main()
