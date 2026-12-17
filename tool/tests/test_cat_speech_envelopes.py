import hashlib
import json
from pathlib import Path
import struct
import sys
import tempfile
import unittest
import wave

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import build_cat_speech_envelopes as speech


class CatEnvelopeTests(unittest.TestCase):
    def fixture(self, root):
        path = root / 'cat.wav'
        # 40ms silent / soft / loud / loud / silent, no synthesis involved.
        with wave.open(str(path), 'wb') as audio:
            audio.setnchannels(1)
            audio.setsampwidth(2)
            audio.setframerate(24000)
            audio.writeframes(b''.join(struct.pack('<h', level) * 960
                                      for level in [0, 3000, 15000, 15000, 0]))
        return path, hashlib.sha256(path.read_bytes()).hexdigest()

    def test_real_pcm_silence_and_amplitude_windows(self):
        with tempfile.TemporaryDirectory() as folder:
            path, digest = self.fixture(Path(folder))
            value = speech.envelope(path, digest)
            self.assertEqual(value['durationMs'], 200)
            self.assertEqual(value['levels'][0], 0)
            self.assertEqual(value['levels'][4], 0)
            self.assertGreater(value['levels'][2], value['levels'][1])
            self.assertEqual(hashlib.sha256(path.read_bytes()).hexdigest(), digest)

    def test_wrong_audio_hash_is_rejected(self):
        with tempfile.TemporaryDirectory() as folder:
            path, _ = self.fixture(Path(folder))
            with self.assertRaisesRegex(ValueError, 'audio_hash_mismatch'):
                speech.envelope(path, 'wrong')

    def test_sidecar_resume_preserves_audio_and_rejects_changed_metadata(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            path, digest = self.fixture(root)
            manifest = {'stories': [{'petType': 'cat', 'storyId': 'cat_1',
                                     'audioFile': 'cat.wav', 'audioSha256': digest}]}
            (root / 'manifest.json').write_text(json.dumps(manifest))
            self.assertEqual(speech.build(root), ['cat_1'])
            original = path.with_suffix('.envelope.json').read_bytes()
            speech.build(root)
            self.assertEqual(path.with_suffix('.envelope.json').read_bytes(), original)
            self.assertEqual(hashlib.sha256(path.read_bytes()).hexdigest(), digest)
            path.with_suffix('.envelope.json').write_text('{}')
            with self.assertRaisesRegex(ValueError, 'existing_envelope_differs'):
                speech.build(root)


if __name__ == '__main__':
    unittest.main()
