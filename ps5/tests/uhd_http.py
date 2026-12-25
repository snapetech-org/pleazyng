# SPDX-License-Identifier: GPL-3.0-or-later
"""Run the UHD upload test over four independently seekable HTTP streams."""
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import re
import subprocess
import sys
import threading


class Media(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_GET(self):
        path = self.server.clips.get(self.path)
        if not path:
            return self.send_error(404)
        size = path.stat().st_size
        range_header = self.headers.get('Range')
        match = re.fullmatch(r'bytes=(\d+)-(\d*)', range_header or 'bytes=0-')
        if not match:
            return self.send_error(416)
        first = int(match[1])
        last = min(int(match[2]), size - 1) if match[2] else size - 1
        if not 0 <= first <= last:
            return self.send_error(416)
        self.send_response(206 if range_header else 200)
        self.send_header('Content-Type', 'video/mp4')
        self.send_header('Accept-Ranges', 'bytes')
        self.send_header('Content-Length', str(last - first + 1))
        if range_header:
            self.send_header('Content-Range', f'bytes {first}-{last}/{size}')
        self.end_headers()
        try:
            with path.open('rb') as source:
                self.connection.sendfile(source, first, last - first + 1)
        except (BrokenPipeError, ConnectionResetError):
            # A seek can abandon the initial request to read the MP4 index.
            pass


def run(player, cycles, paths):
    assert len(paths) == 4 and 2 <= cycles <= 100
    with ThreadingHTTPServer(('127.0.0.1', 0), Media) as server:
        server.clips = {f'/{i}.mp4': Path(p) for i, p in enumerate(paths)}
        urls = [f'http://127.0.0.1:{server.server_port}{p}' for p in server.clips]
        worker = threading.Thread(target=server.serve_forever, daemon=True)
        worker.start()
        try:
            subprocess.run([player, *urls, str(cycles)], check=True, timeout=90 + cycles * 6)
        finally:
            server.shutdown()
            worker.join()


if __name__ == '__main__':
    run(sys.argv[1], int(sys.argv[2]), sys.argv[3:])
