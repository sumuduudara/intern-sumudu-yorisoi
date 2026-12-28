import os
from pathlib import Path
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from story_registration_plan import MAX_PART, PARTS, plan, read_package_file, split_mp3


class Issue46BundleTest(unittest.TestCase):
    def test_reassembly_and_firestore_part_size_limits(self):
        data = b'abcde'*150001
        parts = split_mp3(data)
        self.assertEqual(len(parts), 3)
        self.assertEqual(b''.join(part for _, part in parts), data)
        with self.assertRaisesRegex(ValueError, 'media_part_out_of_range'):
            split_mp3(bytes(MAX_PART*3+1))

    def test_package_paths_never_follow_external_references(self):
        with tempfile.TemporaryDirectory() as directory:
            base = Path(directory)
            root = base/'root'
            root.mkdir()
            (base/'outside').write_bytes(b'outside')
            (root/'inside').write_bytes(b'inside')
            (root/'link').symlink_to(base/'outside')
            self.assertEqual(read_package_file(root, 'inside'), b'inside')
            for path in ('../outside', 'link', str(base/'outside')):
                with self.assertRaisesRegex(ValueError, 'invalid_package_path'):
                    read_package_file(root, path)

    @unittest.skipUnless(os.environ.get('YORISOI_ISSUE45_BUNDLE'), 'External Issue #45 review bundle not supplied')
    def test_current_review_bundle_produces_24_private_plans_without_writes(self):
        draft = plan(Path(os.environ['YORISOI_ISSUE45_BUNDLE']))
        self.assertEqual(len(draft['stories']), 24)
        for row in draft['stories']:
            self.assertEqual(set(row['inputs']), set(PARTS))
            self.assertFalse(row['story']['humanApproved'])
            self.assertFalse(row['story']['isActive'])
            self.assertEqual(row['story']['audioStatus'], 'in_review')
            self.assertIsNone(row['story']['audioPath'])
