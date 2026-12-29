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


class Issue47ReviewServerTest(unittest.TestCase):
    def test_loopback_serves_only_unchanged_review_media_to_allowed_origins(self):
        import hashlib
        from http.client import HTTPConnection
        from http.server import ThreadingHTTPServer
        import json
        from threading import Thread
        from unittest.mock import patch

        from serve_mp3_review import handler

        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            media = b'review media bytes'
            digest = hashlib.sha256(media).hexdigest()
            names = ['test.mp3', 'test.lipsync.json', 'test.envelope.json']
            for name in names:
                (root / name).write_bytes(media)
            (root / 'unlisted.mp3').write_bytes(media)
            (root / 'narrations.json').write_text(json.dumps({
                'status': 'draft', 'humanApproved': False, 'audioApproved': False,
            }))
            (root / 'manifest.json').write_text(json.dumps({'stories': [{
                'audioFile': names[0], 'audioSha256': digest,
                'lipSync': {'path': names[1], 'sha256': digest},
                'speechEnvelope': {'path': names[2], 'sha256': digest},
            }]}))
            with patch('serve_mp3_review.plan') as validate:
                serve = handler(root, root, 8896)
                validate.assert_called_once_with(root)
            with ThreadingHTTPServer(('127.0.0.1', 0), serve) as server:
                thread = Thread(target=server.serve_forever, daemon=True)
                thread.start()
                allowed = 'http://localhost:8896'

                def fetch(path, origin=allowed, method='GET'):
                    client = HTTPConnection(*server.server_address, timeout=5)
                    try:
                        client.request(method, path, headers={'Origin': origin})
                        response = client.getresponse()
                        return response.status, response.headers, response.read()
                    finally:
                        client.close()

                try:
                    code, headers, body = fetch('/test.mp3')
                    self.assertEqual((code, body), (200, media))
                    self.assertEqual(headers['Access-Control-Allow-Origin'], allowed)
                    self.assertEqual(headers['Cache-Control'], 'no-store')
                    self.assertEqual(fetch('/test.lipsync.json')[0], 200)
                    self.assertEqual(fetch('/test.envelope.json')[0], 200)
                    self.assertEqual(fetch('/test.mp3', 'https://example.test')[0], 403)
                    self.assertEqual(fetch('/unlisted.mp3')[0], 404)
                    self.assertEqual(fetch('/../test.mp3')[0], 404)
                    self.assertEqual(fetch('/test.mp3', method='POST')[0], 501)
                    (root / 'test.mp3').write_bytes(b'changed')
                    self.assertEqual(fetch('/test.mp3')[0], 404)
                finally:
                    server.shutdown()
                    thread.join()
