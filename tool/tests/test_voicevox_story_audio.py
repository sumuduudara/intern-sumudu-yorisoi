# coding: utf-8
import copy
import io
import json
from pathlib import Path
import sys
import tempfile
import unittest
import wave
import threading
import urllib.request
import urllib.error
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import voicevox_story_audio as vox


class FakeEngine:
    calls = 0
    def metadata(self):
        profiles = json.loads(vox.PROFILES.read_text())['pets']
        return 'TEST_ONLY', [{'speaker_uuid': p['speaker_uuid'], 'styles': [{'id': p['style_id']}]} for p in profiles.values()]
    def synthesize(self, text, profile, settings):
        self.calls += 1
        output = io.BytesIO()
        with wave.open(output, 'wb') as w:
            w.setnchannels(1); w.setsampwidth(2); w.setframerate(24000)
            w.writeframes(b'\x00\x10' * 24000)
        return output.getvalue(), [{'test_only': True}]


class VoicevoxTests(unittest.TestCase):
    def setUp(self):
        self.archive, self.profiles = vox.load_inputs()

    def test_user_confirmed_mapping_and_version_c_settings(self):
        self.assertEqual({k: p['style_id'] for k,p in self.profiles['pets'].items()},
                         dict(cat=3, rabbit=10, dog=51, dolphin=12))
        self.assertEqual({k: p['speedScale'] for k,p in self.profiles['pets'].items()},
                         dict(cat=.82, rabbit=.8, dog=.74, dolphin=.81))
        self.assertEqual(self.profiles['profile_version'], 'yorisoi-voicevox-local-v2-c')
        self.assertEqual(self.profiles['settings'], dict(
            speedScale=1.0, pitchScale=0.0, intonationScale=.95, volumeScale=1.0,
            pauseLengthScale=1.3, prePhonemeLength=.14, postPhonemeLength=.22,
            outputSamplingRate=24000, outputStereo=False))
        self.assertTrue(self.profiles['pets']['dog']['local_generation_permitted'])

    def test_engine_applies_approved_controls_to_every_chunk_without_changing_reading(self):
        output = io.BytesIO()
        with wave.open(output, 'wb') as audio:
            audio.setnchannels(1); audio.setsampwidth(2); audio.setframerate(24000)
            audio.writeframes(b'\x00\x10' * 2400)
        for pet, profile in self.profiles['pets'].items():
            submitted = []
            original = dict(accent_phrases=[{'accent': 1}], kana='テスト',
                            speedScale=1, intonationScale=1, pauseLengthScale=1)
            def request(path, payload=None, post=False):
                if path.startswith('/audio_query?'):
                    return json.dumps(original).encode()
                submitted.append(copy.deepcopy(payload))
                return output.getvalue()
            engine = vox.Engine()
            text = ('やさしい風が吹いています。' * 9)
            with patch.object(engine, 'request', side_effect=request), patch('builtins.print'):
                data, queries = engine.synthesize(text, profile, self.profiles['settings'])
            self.assertEqual(len(submitted), len(vox.split_text(text)), pet)
            self.assertEqual(queries, submitted)
            self.assertAlmostEqual(vox.wav_info(data)['durationSeconds'], .1 * len(submitted))
            for query in submitted:
                expected = dict(self.profiles['settings'], speedScale=profile['speedScale'])
                self.assertEqual({k:query[k] for k in expected}, expected, pet)
                self.assertEqual(query['accent_phrases'], original['accent_phrases'])
                self.assertEqual(query['kana'], original['kana'])

    def test_all_24_texts_preserved_exactly_by_chunking(self):
        for record in self.archive['drafts']:
            chunks = vox.split_text(record['story_text'])
            self.assertEqual(''.join(chunks), record['story_text'])
            self.assertGreater(len(chunks), 1)

    def test_oversized_sentence_rejected_without_rewriting(self):
        with self.assertRaises(ValueError): vox.split_text('あ'*161)

    def test_fake_batch_generates_18_blocks_6_and_resumes_without_calls(self):
        before = copy.deepcopy(self.archive)
        self.profiles['pets']['dog']['local_generation_permitted'] = False
        with tempfile.TemporaryDirectory() as folder, patch.object(vox.time, 'sleep'):
            engine = FakeEngine()
            with patch('builtins.print'):
                result = vox.generate(Path(folder), engine, self.archive, self.profiles)
                self.assertEqual(len(result['stories']), 18)
                self.assertEqual(len(result['blocked']), 6)
                vox.generate(Path(folder), engine, self.archive, self.profiles)
            self.assertEqual(engine.calls, 18)
            self.assertEqual(len({e['audioFile'] for e in result['stories']}), 18)
            self.assertTrue(all(not e['humanApproved'] and not e['audioApproved'] and e['status']=='draft' for e in result['stories']))
        self.assertEqual(before, self.archive)

    def test_all_24_permitted_profiles_keep_every_output_unapproved(self):
        with tempfile.TemporaryDirectory() as folder, patch.object(vox.time, 'sleep'), patch('builtins.print'):
            engine=FakeEngine()
            result=vox.generate(Path(folder),engine,self.archive,self.profiles)
            self.assertEqual(len(result['stories']),24)
            self.assertEqual(result['blocked'],[])
            self.assertFalse(result['humanApproved'])
            self.assertFalse(result['audioApproved'])
            for entry in result['stories']:
                expected=self.profiles['pets'][entry['petType']]
                self.assertEqual(entry['voice']['style_id'],expected['style_id'])
                self.assertFalse(entry['humanApproved'])

    def test_settings_change_produces_new_configuration_not_overwrite(self):
        with tempfile.TemporaryDirectory() as folder, patch.object(vox.time, 'sleep'), patch('builtins.print'):
            one = copy.deepcopy(self.archive); one['drafts'] = one['drafts'][:1]
            engine = FakeEngine()
            first = vox.generate(Path(folder), engine, one, self.profiles)
            changed = copy.deepcopy(self.profiles); changed['pets']['cat']['speedScale'] = .99
            second = vox.generate(Path(folder), engine, one, changed)
            self.assertNotEqual(first['stories'][0]['audioFile'], second['stories'][0]['audioFile'])
            self.assertEqual(len(list(Path(folder).rglob('*.wav'))), 2)

    def test_truncated_and_silent_wav_rejected(self):
        with self.assertRaises((ValueError, wave.Error, EOFError)):
            vox.wav_info(b'not wav')
        b=io.BytesIO()
        with wave.open(b,'wb') as w:
            w.setnchannels(1);w.setsampwidth(2);w.setframerate(24000);w.writeframes(b'\0\0'*100)
        with self.assertRaises(ValueError): vox.wav_info(b.getvalue())

    def test_local_server_range_and_nonlocal_origin_rejection(self):
        with tempfile.TemporaryDirectory() as folder:
            root=Path(folder)
            (root/'audio.wav').write_bytes(b'RIFF'+b'x'*100)
            (root/'query.json').write_text('private local query')
            (root/'manifest.json').write_text(json.dumps({
                'schemaVersion': 'yorisoi-local-story-audio-v1',
                'status': 'draft', 'humanApproved': False, 'audioApproved': False,
                'stories': [{'audioFile': 'audio.wav', 'audioSha256': vox.sha(b'RIFF'+b'x'*100)}],
            }))
            server=vox.ThreadingHTTPServer(('127.0.0.1',0),vox.handler_for(root))
            worker=threading.Thread(target=server.serve_forever,daemon=True);worker.start()
            try:
                url=f'http://127.0.0.1:{server.server_port}/'
                op=urllib.request.build_opener(urllib.request.ProxyHandler({}))
                request=urllib.request.Request(url+'audio.wav',headers={'Range':'bytes=0-3','Origin':'http://localhost:8894'})
                with op.open(request) as response:
                    self.assertEqual(response.status,206)
                    self.assertEqual(response.read(),b'RIFF')
                    self.assertEqual(response.headers['Access-Control-Allow-Origin'],'http://localhost:8894')
                visemes = urllib.request.Request(url+'dolphin_wav_visemes.json',
                                                  headers={'Origin':'http://localhost:8894'})
                with op.open(visemes) as response:
                    self.assertEqual(json.load(response)['version'], 1)
                for path,origin in [('query.json','http://localhost:8894'),('audio.wav','https://example.com'),
                                    ('dolphin_wav_visemes.json','https://example.com')]:
                    with self.assertRaises(urllib.error.HTTPError):
                        op.open(urllib.request.Request(url+path,headers={'Origin':origin}))
                (root/'audio.wav').write_bytes(b'ALTERED_AUDIO')
                with self.assertRaises(urllib.error.HTTPError):
                    op.open(urllib.request.Request(url+'audio.wav',headers={'Origin':'http://localhost:8894'}))
            finally:
                server.shutdown();server.server_close();worker.join()

    def test_engine_never_uses_remote_endpoint(self):
        with self.assertRaises(ValueError): vox.Engine('https://example.com')


if __name__=='__main__': unittest.main()
