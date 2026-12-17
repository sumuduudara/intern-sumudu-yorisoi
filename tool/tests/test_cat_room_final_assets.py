"""Offline checks for the new final-reference layers; no API or image packages."""
import hashlib
import json
from pathlib import Path
import struct
import unittest
import zlib

ROOT = Path(__file__).resolve().parents[2]
ASSETS = ROOT / 'assets/images/story_list/cat_room_final'


class CatFinalAssetTests(unittest.TestCase):
    def test_separate_layers_match_manifest(self):
        manifest = json.loads((ASSETS / 'manifest.json').read_text())
        names = {'background', 'bed', 'seat', 'ball', 'foreground'}
        self.assertEqual({p.stem for p in ASSETS.glob('*.png')}, names)
        for name in names:
            with self.subTest(name=name):
                entry = manifest[name]
                data = (ASSETS / entry['file']).read_bytes()
                self.assertEqual(hashlib.sha256(data).hexdigest(), entry['sha256'])
                self.assertEqual(data[:8], b'\x89PNG\r\n\x1a\n')
                width, height, depth, color = struct.unpack('>IIBB', data[16:26])
                self.assertEqual([width, height], entry['size'])
                self.assertEqual((depth, color), (8, 6))
                pos = 8
                while pos < len(data):
                    length = struct.unpack('>I', data[pos:pos + 4])[0]
                    chunk = data[pos + 4:pos + 8 + length]
                    expected = struct.unpack('>I', data[pos + 8 + length:pos + 12 + length])[0]
                    self.assertEqual(zlib.crc32(chunk) & 0xffffffff, expected)
                    pos += length + 12
                self.assertEqual(pos, len(data))

    def test_foreground_uses_same_scene_coordinate_space(self):
        manifest = json.loads((ASSETS / 'manifest.json').read_text())
        self.assertEqual(manifest['background']['size'], [941, 1000])
        self.assertEqual(manifest['foreground']['size'], manifest['background']['size'])
        self.assertIn('same scene coordinates', manifest['foreground']['method'])
        self.assertEqual(len(manifest['referenceSha256']), 64)


if __name__ == '__main__':
    unittest.main()
