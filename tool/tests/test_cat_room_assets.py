"""Offline integrity checks; no network, audio regeneration or third-party libs."""
import hashlib
import json
from pathlib import Path
import struct
import unittest
import zlib

ROOT = Path(__file__).resolve().parents[2]
ASSETS = ROOT / 'assets/images/story_list/cat_animation/complete'
MANIFEST = json.loads((ASSETS / 'manifest.json').read_text())


class CatRoomAssetTests(unittest.TestCase):
    def test_all_prepared_pngs_match_manifest(self):
        self.assertEqual(len(MANIFEST['pngFiles']), 40)
        self.assertEqual({p.name for p in ASSETS.glob('*.png')}, set(MANIFEST['pngFiles']))
        for name, entry in MANIFEST['pngFiles'].items():
            with self.subTest(name=name):
                self.assertEqual(hashlib.sha256((ASSETS / name).read_bytes()).hexdigest(), entry['sha256'])

    def test_png_dimensions_alpha_and_chunk_integrity(self):
        for name, entry in MANIFEST['pngFiles'].items():
            with self.subTest(name=name):
                data = (ASSETS / name).read_bytes()
                self.assertEqual(data[:8], b'\x89PNG\r\n\x1a\n')
                w, h, depth, color = struct.unpack('>IIBB', data[16:26])
                self.assertEqual([w, h], entry['size'])
                self.assertEqual((depth, color), (8, 6))
                pos = 8
                while pos < len(data):
                    length = struct.unpack('>I', data[pos:pos + 4])[0]
                    chunk = data[pos + 4:pos + 8 + length]
                    expected = struct.unpack('>I', data[pos + 8 + length:pos + 12 + length])[0]
                    self.assertEqual(zlib.crc32(chunk) & 0xffffffff, expected)
                    pos += length + 12
                self.assertEqual(pos, len(data))

    def test_approved_artwork_and_audio_unchanged(self):
        for name, digest in MANIFEST['protectedOriginals'].items():
            with self.subTest(name=name):
                self.assertEqual(hashlib.sha256((ROOT / name).read_bytes()).hexdigest(), digest)

    def test_reconstruction_and_reference_only_art_are_explicit(self):
        x0, y0, x1, y1 = MANIFEST['cleanFloorChangedBounds']
        self.assertGreaterEqual(x0, 48)
        self.assertGreaterEqual(y0, 930)
        self.assertLessEqual(x1, 410)
        self.assertLessEqual(y1, 1160)
        self.assertTrue(MANIFEST['tailSplitReconstructsOriginal'])
        self.assertIn('jump_up_06.png', MANIFEST['runtimeExcluded'])
        self.assertTrue(any('candidate' in p for p in MANIFEST['runtimeExcluded']))


if __name__ == '__main__':
    unittest.main()
