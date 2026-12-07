import hashlib
import json
from pathlib import Path
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import test_cat_speech_envelopes as cat_tests
import build_cat_speech_envelopes as speech


class PetEnvelopeTests(unittest.TestCase):
    def test_all_pets_build_idempotently_without_modifying_audio_or_cat(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            audio, digest = cat_tests.CatEnvelopeTests().fixture(root)
            rows=[]
            for pet in ['cat', 'rabbit', 'dog', 'dolphin']:
                path=root/(pet+'.wav')
                if path != audio:
                    path.write_bytes(audio.read_bytes())
                rows.append(dict(petType=pet, storyId=pet+'_1', audioFile=path.name,
                                 audioSha256=digest))
            (root/'manifest.json').write_text(json.dumps({'stories':rows}))
            speech.build(root)
            cat=(root/'cat.envelope.json').read_bytes()
            result=speech.build(root, ('cat', 'rabbit', 'dog', 'dolphin'))
            self.assertEqual(len(result),4)
            self.assertEqual(len(list(root.glob('*.envelope.json'))),4)
            self.assertEqual((root/'cat.envelope.json').read_bytes(),cat)
            speech.build(root, ('cat', 'rabbit', 'dog', 'dolphin'))
            for row in rows:
                p=root/row['audioFile']
                self.assertEqual(hashlib.sha256(p.read_bytes()).hexdigest(),digest)
                env=json.loads(p.with_suffix('.envelope.json').read_text())
                self.assertEqual(env['audioSha256'],digest)
                self.assertTrue(any(x==0 for x in env['levels']))
                self.assertTrue(any(x>.55 for x in env['levels']))

if __name__ == '__main__':
    unittest.main()
