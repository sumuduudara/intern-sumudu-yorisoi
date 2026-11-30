# coding: utf-8
"""All Cloud responses/auth are fakes. The tone is an existing original local fixture."""
import base64
import contextlib
import copy
import io
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
import urllib.error
from unittest.mock import Mock, patch
import wave

TOOL = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(TOOL))
import generate_story_audio as audio

FIXTURE = audio.ROOT / 'tools/issue4_package_check/assets/audio/test.mp3'


class StoryAudioTest(unittest.TestCase):
    def setUp(self):
        self.config = json.loads(audio.DEFAULT_CONFIG.read_text())
        self.archive = json.loads(audio.DEFAULT_ARCHIVE.read_text())
        self.before = copy.deepcopy(self.archive)
        self.plans = audio.validate_archive(self.archive, self.config)
        self.records = self.archive['drafts']
        self.mp3 = FIXTURE.read_bytes()
        self.folder = tempfile.TemporaryDirectory()
        self.addCleanup(self.folder.cleanup)
        self.output = Path(self.folder.name)
        self.client = Mock()
        self.client.synthesize.return_value = self.mp3

    def batch(self, **kwargs):
        return audio.Batch(self.output, self.client, validator=audio.mp3_frames, sleep=lambda _: None, **kwargs)

    def run_one(self, **kwargs):
        return self.batch(**kwargs).run(self.records[:1], self.plans[:1], self.config, 2)

    def authorization(self):
        return dict(schema_version='yorisoi-tts-authorization-v1', project_id='example-test-project',
                    reviewer_id='TEST_REVIEWER_NOT_REAL', reviewed_at='2026-01-01T00:00:00Z',
                    billing_authorized=True, max_requests=48,
                    stories=[dict(story_id=p['story_id'], revision=p['revision'],
                                  content_sha256=p['content_sha256'], configuration_sha256=p['configuration_sha256'],
                                  text_reviewed=True, safety_reviewed=True, rights_reviewed=True,
                                  read_aloud_reviewed=True) for p in self.plans])

    def test_fake_success_24_and_resume_without_api(self):
        result = self.batch().run(self.records, self.plans, self.config, 48)
        self.assertEqual(self.client.synthesize.call_count, 24)
        self.assertEqual(len(result['results']), 24)
        result = self.batch().run(self.records, self.plans, self.config, 48)
        self.assertTrue(all(r['outcome'] == 'reused_unreviewed' for r in result['results']))
        self.assertEqual(self.client.synthesize.call_count, 24)
        self.assertEqual(self.archive, self.before)
        for journal in self.output.glob('*/*/journal.json'):
            value = json.loads(journal.read_text())
            self.assertEqual(value['status'], 'draft')
            self.assertIs(value['human_approved'], False)
            self.assertEqual(value['audio_status'], 'in_review')

    def test_one_bounded_retry_on_429(self):
        self.client.synthesize.side_effect = [audio.AudioError('rate_limited'), self.mp3]
        self.assertEqual(self.run_one()['results'][0]['outcome'], 'generated_unreviewed')
        self.assertEqual(self.client.synthesize.call_count, 2)

    def test_two_429s_stop_batch_and_cannot_retry_on_resume(self):
        self.client.synthesize.side_effect = audio.AudioError('rate_limited')
        result = self.batch().run(self.records, self.plans, self.config, 48)
        self.assertEqual(len(result['results']), 1)
        self.assertEqual(self.client.synthesize.call_count, 2)
        self.run_one()
        self.assertEqual(self.client.synthesize.call_count, 2)

    def test_unknown_delivery_never_retried_including_resume(self):
        self.client.synthesize.side_effect = audio.AudioError('delivery_unknown')
        self.run_one()
        self.run_one()
        self.assertEqual(self.client.synthesize.call_count, 1)

    def test_auth_failure_stops_other_23_jobs(self):
        self.client.synthesize.side_effect = audio.AudioError('permission_denied')
        result = self.batch().run(self.records, self.plans, self.config, 48)
        self.assertEqual(len(result['results']), 1)
        self.assertEqual(self.client.synthesize.call_count, 1)

    def test_invalid_mp3_is_preserved_not_retried_and_next_story_proceeds(self):
        self.client.synthesize.side_effect = [b'not mp3', self.mp3]
        result = self.batch().run(self.records[:2], self.plans[:2], self.config, 4)
        self.assertEqual(result['results'][0]['outcome'], 'invalid_mp3')
        self.assertEqual(result['results'][1]['outcome'], 'generated_unreviewed')
        self.assertEqual(len(list(self.output.glob('*/*/*.mp3'))), 2)

    def test_budget_persists_across_resume(self):
        self.batch().run(self.records[:2], self.plans[:2], self.config, 1)
        self.batch().run(self.records[:2], self.plans[:2], self.config, 1)
        self.assertEqual(self.client.synthesize.call_count, 1)

    def test_human_stop_between_stories_and_resume(self):
        def stop():
            return self.client.synthesize.call_count == 1
        result = self.batch(stop=stop).run(self.records, self.plans, self.config, 48)
        self.assertTrue(result['stopped'])
        self.assertEqual(self.client.synthesize.call_count, 1)
        self.batch().run(self.records[:2], self.plans[:2], self.config, 48)
        self.assertEqual(self.client.synthesize.call_count, 2)

    def test_interrupt_after_dispatch_leaves_blocking_journal(self):
        self.client.synthesize.side_effect = KeyboardInterrupt()
        with self.assertRaises(KeyboardInterrupt):
            self.run_one()
        self.run_one()
        self.assertEqual(self.client.synthesize.call_count, 1)
        journal = next(self.output.glob('*/*/journal.json'))
        self.assertEqual(json.loads(journal.read_text())['state'], 'dispatching')

    def test_corrupted_existing_output_does_not_regenerate(self):
        self.run_one()
        next(self.output.glob('*/*/*.mp3')).write_bytes(b'corrupt')
        with self.assertRaisesRegex(audio.AudioError, 'existing_output_corrupt'):
            self.run_one()
        self.assertEqual(self.client.synthesize.call_count, 1)

    def test_batch_lock_prevents_concurrent_calls(self):
        with open(self.output / '.batch.lock', 'a') as lock:
            audio.fcntl.flock(lock, audio.fcntl.LOCK_EX | audio.fcntl.LOCK_NB)
            with self.assertRaisesRegex(audio.AudioError, 'batch_busy'):
                self.run_one()
        self.client.synthesize.assert_not_called()

    def test_human_review_is_hash_bound_and_not_publication_approval(self):
        auth = self.authorization()
        audio.validate_authorization(auth, self.plans, 'example-test-project')
        self.assertEqual(self.archive, self.before)
        for key, bad in [('content_sha256', '0'*64), ('configuration_sha256', '0'*64),
                         ('revision', 1), ('safety_reviewed', False)]:
            changed = copy.deepcopy(auth)
            changed['stories'][0][key] = bad
            with self.assertRaises(ValueError):
                audio.validate_authorization(changed, self.plans, 'example-test-project')

    def test_missing_billing_and_duplicate_reviews_rejected(self):
        auth = self.authorization()
        auth['billing_authorized'] = False
        with self.assertRaises(ValueError):
            audio.validate_authorization(auth, self.plans, 'example-test-project')
        auth = self.authorization()
        auth['stories'].append(auth['stories'][0])
        with self.assertRaises(ValueError):
            audio.validate_authorization(auth, self.plans, 'example-test-project')

    def test_voice_rate_pitch_and_body_are_real_configuration(self):
        request = audio.request_for(self.records[0], self.config)
        self.assertEqual(request['input']['text'], self.records[0]['story_text'])
        self.assertEqual(request['voice']['name'], 'ja-JP-Standard-A')
        self.assertEqual(request['audioConfig']['speakingRate'], .9)
        self.assertEqual(request['audioConfig']['pitch'], -1)
        self.assertEqual(request['audioConfig']['audioEncoding'], 'MP3')

    def google(self, raw):
        response = Mock()
        response.read.return_value = raw
        opener = Mock()
        opener.open.return_value.__enter__ = Mock(return_value=response)
        opener.open.return_value.__exit__ = Mock(return_value=False)
        return audio.GoogleTts('example-test-project', token_provider=lambda: 'FAKE_TEST_TOKEN', opener=opener)

    def test_mock_http_decodes_audio_and_uses_exact_endpoint(self):
        client = self.google(json.dumps({'audioContent': base64.b64encode(self.mp3).decode()}).encode())
        result = client.synthesize(audio.request_for(self.records[0], self.config))
        self.assertEqual(result, self.mp3)
        request = client.opener.open.call_args.args[0]
        self.assertEqual(request.full_url, 'https://texttospeech.googleapis.com/v1/text:synthesize')
        self.assertEqual(request.get_header('X-goog-user-project'), 'example-test-project')

    def test_backend_errors_are_sanitized(self):
        for status, code in [(400, 'invalid_request'), (401, 'unauthenticated'),
                             (403, 'permission_denied'), (429, 'rate_limited'), (503, 'delivery_unknown')]:
            client = self.google(b'')
            client.opener.open.side_effect = urllib.error.HTTPError('https://example.invalid', status,
                'SECRET_BACKEND_BODY', {}, io.BytesIO(b'PRIVATE_INPUT'))
            with self.assertRaises(audio.AudioError) as raised:
                client.synthesize({})
            self.assertEqual(str(raised.exception), code)

    def test_timeout_and_invalid_json_base64_are_safe(self):
        client = self.google(b'')
        client.opener.open.side_effect = TimeoutError('PRIVATE_INPUT')
        with self.assertRaisesRegex(audio.AudioError, '^delivery_unknown$'):
            client.synthesize({})
        for raw in [b'not json', b'{}', b'{"audioContent":"%%%"}', b'{"audioContent":""}']:
            with self.assertRaisesRegex(audio.AudioError, '^invalid_audio_response$'):
                self.google(raw).synthesize({})

    def test_redirect_is_not_followed(self):
        self.assertIsNone(audio.NoRedirect().redirect_request(None, None, None, None, None, None))

    def test_adc_missing_never_prints_subprocess_output(self):
        with patch.object(audio.subprocess, 'run', side_effect=FileNotFoundError('SECRET')):
            with self.assertRaisesRegex(audio.AudioError, '^credentials_unavailable$'):
                audio.GoogleTts.adc_token()

    def test_real_original_tone_has_valid_mp3_frames(self):
        result = audio.mp3_frames(self.mp3)
        self.assertGreater(result['frame_count'], 2)
        self.assertTrue(1 <= result['frame_duration_seconds'] < 2)

    def test_mp3_truncation_corruption_and_disguised_wav(self):
        for data in [b'', b'RIFF' + b'x'*100, self.mp3[:-20], self.mp3[:100], b'ID3', b'\xff'*500]:
            with self.assertRaises(audio.AudioError):
                audio.mp3_frames(data)

    def test_decoder_missing_is_a_blocker(self):
        with patch.object(audio.shutil, 'which', return_value=None):
            with self.assertRaisesRegex(audio.AudioError, 'ffmpeg_required'):
                audio.decode_mp3(self.mp3)

    def decoder_run(self, args, **kwargs):
        with wave.open(args[-1], 'wb') as out:
            out.setnchannels(1)
            out.setsampwidth(2)
            out.setframerate(16000)
            out.writeframes(b'\x00\x10'*16000)

    def test_decoder_metadata_using_mocked_pcm_not_live_tts(self):
        with patch.object(audio.shutil, 'which', return_value='/mock/ffmpeg'), \
             patch.object(audio.subprocess, 'run', side_effect=self.decoder_run):
            metadata = audio.decode_mp3(self.mp3)
        self.assertEqual(metadata['actual_duration_seconds'], 1)
        self.assertFalse(metadata['duration_target_met'])

    def test_decoder_rejects_decode_failure(self):
        with patch.object(audio.shutil, 'which', return_value='/mock/ffmpeg'), \
             patch.object(audio.subprocess, 'run', side_effect=subprocess.CalledProcessError(1, 'ffmpeg')):
            with self.assertRaisesRegex(audio.AudioError, 'mp3_decode_failed'):
                audio.decode_mp3(self.mp3)

    def test_silent_output_rejected(self):
        def silent(args, **kwargs):
            with wave.open(args[-1], 'wb') as out:
                out.setnchannels(1)
                out.setsampwidth(2)
                out.setframerate(16000)
                out.writeframes(b'\x00\x00'*16000)
        with patch.object(audio.shutil, 'which', return_value='/mock/ffmpeg'), \
             patch.object(audio.subprocess, 'run', side_effect=silent):
            with self.assertRaisesRegex(audio.AudioError, 'empty_or_silent_audio'):
                audio.decode_mp3(self.mp3)

    def test_stop_prevents_second_request_after_429(self):
        self.client.synthesize.side_effect = audio.AudioError('rate_limited')
        result = self.run_one(stop=lambda: self.client.synthesize.call_count == 1)
        self.assertTrue(result['stopped'])
        self.assertEqual(self.client.synthesize.call_count, 1)

    def test_execute_missing_decoder_blocks_before_client_creation(self):
        auth = self.output / 'authorization.json'
        auth.write_text(json.dumps(self.authorization()))
        args = ['generate_story_audio.py', '--execute', '--allow-billable',
                '--authorization', str(auth), '--project', 'example-test-project',
                '--output', str(self.output / 'builds')]
        with patch.object(sys, 'argv', args), \
             patch.object(audio.shutil, 'which', side_effect=lambda name: '/fake/gcloud' if name == 'gcloud' else None), \
             patch.object(audio, 'GoogleTts') as client, contextlib.redirect_stdout(io.StringIO()) as stdout:
            self.assertEqual(audio.main(), 1)
            client.assert_not_called()
        self.assertIn('ffmpeg_required', stdout.getvalue())
        self.assertFalse((self.output / 'builds').exists())

    def test_cli_dry_run_and_execute_without_permission(self):
        command = [sys.executable, '-B', str(TOOL / 'generate_story_audio.py')]
        result = subprocess.run(command, capture_output=True, text=True)
        self.assertEqual(result.returncode, 0)
        self.assertEqual(json.loads(result.stdout)['api_calls'], 0)
        blocked = subprocess.run(command + ['--execute'], capture_output=True, text=True)
        self.assertEqual(blocked.returncode, 1)
        self.assertIn('BLOCKED', blocked.stdout)


if __name__ == '__main__':
    unittest.main()
