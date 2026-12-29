"""Serve verified, unapproved Issue #45 media to the loopback debug UI only."""
import argparse
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
from pathlib import Path

from story_registration_plan import plan, read_package_file
from voicevox_story_audio import sha


def handler(source, bundle, preview_port):
    plan(bundle)
    manifest = (bundle/'manifest.json').read_bytes()
    narration = (source/'narrations.json').read_bytes()
    catalog = json.loads(narration)
    if (catalog.get('status') != 'draft' or catalog.get('humanApproved') is not False or
            catalog.get('audioApproved') is not False):
        raise ValueError('Expected unapproved narration catalog')
    allowed = {}
    for item in json.loads(manifest)['stories']:
        allowed[item['audioFile']] = ('audio/mpeg', item['audioSha256'])
        for key in ('lipSync', 'speechEnvelope'):
            ref = item[key]
            allowed[ref['path']] = ('application/json', ref['sha256'])
    origins = {f'http://localhost:{preview_port}', f'http://127.0.0.1:{preview_port}'}

    class ReviewHandler(BaseHTTPRequestHandler):
        def do_GET(self):
            origin = self.headers.get('Origin')
            if origin is not None and origin not in origins:
                self.send_error(403)
                return
            path = self.path.removeprefix('/')
            if path in ('manifest.json', 'narrations.json'):
                mime = 'application/json'
                body = manifest if path == 'manifest.json' else narration
            elif path in allowed:
                mime, digest = allowed[path]
                try:
                    body = read_package_file(bundle, path)
                    if sha(body) != digest:
                        raise ValueError('Media changed since planning')
                except (ValueError, OSError):
                    self.send_error(404)
                    return
            else:
                self.send_error(404)
                return
            self.send_response(200)
            self.send_header('Content-Type', mime)
            self.send_header('Content-Length', str(len(body)))
            self.send_header('Cache-Control', 'no-store')
            if origin:
                self.send_header('Access-Control-Allow-Origin', origin)
                self.send_header('Vary', 'Origin')
            self.end_headers()
            self.wfile.write(body)

        def log_message(self, *_):
            pass

    return ReviewHandler


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source', type=Path, required=True)
    parser.add_argument('--bundle', type=Path, required=True)
    parser.add_argument('--preview-port', type=int, default=8896)
    args = parser.parse_args()
    with ThreadingHTTPServer(('127.0.0.1', 8897), handler(args.source, args.bundle, args.preview_port)) as server:
        print('Unapproved MP3 review only · 127.0.0.1:8897', flush=True)
        server.serve_forever()
