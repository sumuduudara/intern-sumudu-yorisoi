"""Offline integrity checks: originals, cached layers, crop edges, and registration."""
import hashlib
import json
from pathlib import Path
import struct
import unittest

ROOT = Path(__file__).resolve().parents[2]


class RoomCloudLayerTests(unittest.TestCase):
    def test_originals_and_every_derived_layer_have_verified_hashes(self):
        for room, count in [('rabbit', 3), ('dog', 4), ('dolphin', 2)]:
            with self.subTest(room=room):
                folder = ROOT / 'assets/images/story_list/room_clouds' / room
                data = json.loads((folder / 'manifest.json').read_text())
                self.assertEqual(data['schemaVersion'], 'yorisoi-original-cloud-layers-v1')
                self.assertEqual(hashlib.sha256((ROOT / data['sourceAsset']).read_bytes()).hexdigest(), data['sourceSha256'])
                self.assertEqual(data['originReconstructionMaxError'], 0)
                self.assertEqual(len(data['clouds']), count)
                self.assertEqual(hashlib.sha256((folder / data['background']).read_bytes()).hexdigest(), data['backgroundSha256'])
                for layer in data['clouds'] + ([data['foreground']] if 'foreground' in data else []):
                    raw = (folder / layer['file']).read_bytes()
                    self.assertEqual(hashlib.sha256(raw).hexdigest(), layer['sha256'])
                    self.assertEqual(raw[:8], b'\x89PNG\r\n\x1a\n')
                    w, h = struct.unpack('>II', raw[16:24])
                    x0, y0, x1, y1 = layer['bounds']
                    self.assertEqual((w, h), (x1-x0, y1-y0))
                for cloud in data['clouds']:
                    x0, _, x1, _ = cloud['bounds']
                    if x0 == 0:
                        self.assertEqual(cloud['edge'], 'left')
                    if x1 == data['size'][0]:
                        self.assertEqual(cloud['edge'], 'right')
                    self.assertIn(cloud['turns'], [1, 2, 3])
                self.assertIn(f'assets/images/story_list/room_clouds/{room}/', (ROOT / 'pubspec.yaml').read_text())

    def test_no_cloud_assets_or_character_replacements_for_indoor_cat(self):
        self.assertFalse((ROOT / 'assets/images/story_list/room_clouds/cat').exists())
        source = (ROOT / 'lib/presentation/screens/pet_radio_preview_screen.dart').read_text()
        self.assertIn('walkingEnabled: false', source)
        self.assertNotIn('PetEnvironmentIntegration(\n                          pet: StoryPet.cat', source)


if __name__ == '__main__':
    unittest.main()
