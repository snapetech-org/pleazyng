# SPDX-License-Identifier: GPL-3.0-or-later
"""Exercise the real preview decoders over loopback using the controller fixture."""
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import subprocess
import sys
import tempfile
from threading import Thread


class Feeds(BaseHTTPRequestHandler):
    def do_GET(self):
        entry = self.server.feeds.get(self.path)
        if not entry or self.headers.get('User-Agent') != entry[0]:
            self.send_error(403)
            return
        self.send_response(200)
        self.send_header('Content-Type', 'video/mp4')
        self.send_header('Content-Length', str(len(entry[1])))
        self.end_headers()
        self.wfile.write(entry[1])


def run(binary):
    with tempfile.TemporaryDirectory() as tmp, ThreadingHTTPServer(('127.0.0.1', 0), Feeds) as server:
        server.feeds = {}
        for i, color in enumerate(('red', 'blue', 'yellow', 'lime')):
            video = Path(tmp) / f'{i}.mp4'
            subprocess.run([
                'ffmpeg', '-nostdin', '-v', 'error', '-f', 'lavfi', '-i',
                f'color={color}:s={"3840x2160" if i == 1 else "1920x1080"}:r=24', '-f', 'lavfi', '-i',
                f'sine=frequency={330*(i+1)}:sample_rate=44100',
                '-t', '6', '-c:a', 'aac', '-c:v', 'libx264', '-preset', 'ultrafast',
                '-pix_fmt', 'yuv420p', '-colorspace', 'smpte170m', '-threads', '2', '-movflags', '+faststart', video,
            ], check=True)
            server.feeds['/' + video.name] = (f'pane-{i}', video.read_bytes())
        (Path(tmp) / 'direct.mp4').write_bytes(server.feeds['/0.mp4'][1])
        thread = Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            subprocess.run([binary, f'http://127.0.0.1:{server.server_port}'],
                           cwd=tmp, check=True, timeout=30)
        finally:
            server.shutdown()
            thread.join()


if __name__ == '__main__':
    run(Path(sys.argv[1]).resolve())
