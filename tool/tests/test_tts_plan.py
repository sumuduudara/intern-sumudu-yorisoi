# coding: utf-8
"""Local specification tests: never contact Google Cloud."""
import copy
import importlib.util
import json
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SPEC = importlib.util.spec_from_file_location('tts_plan', ROOT / 'tool/validate_tts_plan.py')
tts = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(tts)


class TtsPlanTest(unittest.TestCase):
    def setUp(self):
        self.config = json.loads(tts.DEFAULT_CONFIG.read_text(encoding='utf-8'))
        self.archive = json.loads(tts.DEFAULT_ARCHIVE.read_text(encoding='utf-8'))
        self.record = copy.deepcopy(self.archive['drafts'][0])

    def test_actual_24_drafts_are_valid_and_blocked(self):
        plans = tts.validate_archive(self.archive, self.config)
        self.assertEqual(len(plans), 24)
        self.assertTrue(all(p['generation_allowed'] is False for p in plans))
        self.assertTrue(all(p['blocked_reason'] == 'human_text_approval_required' for p in plans))
        self.assertTrue(all('_r003.mp3' in p['planned_asset_path'] for p in plans))

    def test_input_is_not_mutated(self):
        original = copy.deepcopy(self.archive)
        tts.validate_archive(self.archive, self.config)
        self.assertEqual(self.archive, original)

    def test_configuration_is_repeatable_and_key_order_independent(self):
        first = tts.plan_record(self.record, self.config)
        reordered = dict(reversed(list(self.config.items())))
        self.assertEqual(first, tts.plan_record(self.record, reordered))

    def test_settings_change_invalidates_configuration_hash(self):
        first = tts.plan_record(self.record, self.config)
        for field, value in [('speaking_rate', 0.91), ('pitch', -1.5),
                             ('voice_name', 'ja-JP-Standard-B')]:
            changed = copy.deepcopy(self.config)
            changed['pets']['cat'][field] = value
            self.assertNotEqual(first['configuration_sha256'],
                                tts.plan_record(self.record, changed)['configuration_sha256'])

    def test_revision_and_profile_version_invalidate_configuration(self):
        first = tts.plan_record(self.record, self.config)['configuration_sha256']
        self.record['revision'] = 4
        self.record['audio_handoff']['source_revision'] = 4
        result = tts.plan_record(self.record, self.config)
        self.assertNotEqual(first, result['configuration_sha256'])
        self.assertTrue(result['planned_asset_path'].endswith('_r004.mp3'))
        self.config['profile_version'] = 'yorisoi-ja-standard-v2'
        self.assertNotEqual(result['configuration_sha256'],
                            tts.plan_record(self.record, self.config)['configuration_sha256'])

    def test_invalid_record_fields(self):
        changes = [('story_id', '../sad_cat_001'), ('revision', 0), ('revision', True),
                   ('language', 'en-US'), ('status', 'approved_text'),
                   ('human_approved', True), ('character_count', 1),
                   ('content_sha256', '0' * 64), ('story_text', 'short')]
        for field, value in changes:
            with self.subTest(field=field, value=value):
                record = copy.deepcopy(self.record)
                record[field] = value
                with self.assertRaises(ValueError):
                    tts.plan_record(record, self.config)

    def test_mapping_and_stale_audio_revision_rejected(self):
        self.record['pet']['key'] = 'dog'
        with self.assertRaises(ValueError):
            tts.plan_record(self.record, self.config)
        self.record['pet']['key'] = 'cat'
        self.record['audio_handoff']['source_revision'] = 1
        with self.assertRaises(ValueError):
            tts.plan_record(self.record, self.config)

    def test_unreviewed_pronunciation_overrides_rejected(self):
        self.record['audio_handoff']['pronunciation_notes'] = ['read differently']
        with self.assertRaises(ValueError):
            tts.plan_record(self.record, self.config)

    def test_invalid_provider_encoding_voice_rate_pitch(self):
        for field, value in [('provider', 'ollama'), ('audio_encoding', 'LINEAR16'),
                             ('language_code', 'en-US'), ('max_input_bytes', 99999)]:
            config = copy.deepcopy(self.config)
            config[field] = value
            with self.assertRaises(ValueError):
                tts.validate_config(config)
        for field, value in [('voice_name', 'ja-JP-Chirp3-HD-Achernar'),
                             ('speaking_rate', 0.24), ('speaking_rate', 2.01),
                             ('pitch', -21), ('pitch', 21), ('pitch', True),
                             ('pitch', float('nan'))]:
            config = copy.deepcopy(self.config)
            config['pets']['cat'][field] = value
            with self.assertRaises(ValueError):
                tts.validate_config(config)

    def test_duplicate_and_missing_records_rejected(self):
        self.archive['drafts'][1] = copy.deepcopy(self.archive['drafts'][0])
        with self.assertRaises(ValueError):
            tts.validate_archive(self.archive, self.config)
        self.archive['drafts'].pop()
        with self.assertRaises(ValueError):
            tts.validate_archive(self.archive, self.config)

    def test_exact_length_boundaries(self):
        for count in [599, 600, 900, 901]:
            record = copy.deepcopy(self.record)
            record['story_text'] = 'あなた' + 'あ' * (count - 3)
            record['narrative']['welcome'] = record['story_text']
            record['narrative']['closing'] = record['story_text']
            record['character_count'] = count
            record['content_sha256'] = tts.digest(record['story_text'].encode())
            record['audio_handoff']['source_content_sha256'] = record['content_sha256']
            if count in [600, 900]:
                self.assertEqual(tts.plan_record(record, self.config)['character_count'], count)
            else:
                with self.assertRaises(ValueError):
                    tts.plan_record(record, self.config)


if __name__ == '__main__':
    unittest.main()
