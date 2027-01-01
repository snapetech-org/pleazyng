# SPDX-License-Identifier: GPL-3.0-or-later
"""Local HTTPS server for the generated app networking and Plex code."""
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import ssl
import subprocess
import threading


class Handler(BaseHTTPRequestHandler):
    def handle_one_request(self):
        try:
            super().handle_one_request()
        finally:
            if getattr(self, 'path', '') == '/forbidden':
                self.server.stops.append("redirect")

    def log_message(self, *args):
        pass

    def check(self):
        assert self.headers.get_all('Accept') == ['application/json']
        assert not self.headers.get('X-Pleazyng-Private')
        if self.path.startswith('/LiveTv/'):
            assert self.headers['X-Emby-Token'] == 'test'
        else:
            assert len(self.headers['X-Plex-Client-Identifier']) > 16
            assert self.headers['X-Plex-Platform'] == 'PlayStation 5'

    def send(self, status, payload=b'', content_range=None, location=None):
        self.send_response(status)
        if status != 204:
            self.send_header('Content-Length', str(len(payload)))
        if self.path == '/media/4':
            self.send_header('ETag', '"strong"')
        if self.path == '/media/5':
            self.send_header('ETag', 'W/"weak"')
        if content_range:
            self.send_header('Content-Range', content_range)
        if location:
            self.send_header('Location', location)
        self.end_headers()
        self.wfile.write(payload)

    def do_POST(self):
        self.check()
        data = self.rfile.read(int(self.headers['Content-Length']))
        if self.path == '/LiveTv/Timers':
            assert data == b'{}' and self.headers.get_all('Content-Type') == ['application/json']
            return self.send(204)
        assert self.path == '/api/v2/pins' and data == b'strong=false'
        assert self.headers.get_all('Content-Type') == ['application/x-www-form-urlencoded']
        self.send(201, b'{"code":"B9ZZ","id":3345678901,"expiresIn":75}')

    def do_DELETE(self):
        if self.path.startswith('/base/'):
            assert self.path == '/base/Videos/ActiveEncodings?deviceId=console%2F1&playSessionId=a%2Bb%26x%3D1%25'
            assert self.headers['X-Emby-Token'] == 'fixture'
            assert not self.headers.get('X-Pleazyng-No-Redirect')
            assert not self.headers.get('X-Pleazyng-Private')
            self.server.stops.append("video")
            return self.send(307, location='/forbidden')
        self.check()
        assert self.path == '/LiveTv/Timers/Sample'
        self.send(204)

    def do_GET(self):
        if self.path.startswith('/pms/'):
            session = self.headers['X-Plex-Client-Identifier']
            assert len(session) == 32 and self.headers['X-Plex-Token'] == 'fixture'
            assert self.path == '/pms/video/:/transcode/universal/stop?session=' + session
            self.server.stops.append("plex")
            return self.send(204)
        if self.path.startswith('/media/'):
            assert not self.headers.get('X-Pleazyng-Private')
            assert self.headers.get('Range') == 'bytes=24-27'
            assert self.headers.get('X-Plex-Token') == 'test'
            self.server.ranges.append(self.path)
            assert not self.headers.get('X-Pleazyng-Checkpoint')
            if self.path in ('/media/0', '/media/4', '/media/5', '/media/6'):
                return self.send(206, b'ABCD', 'bytes 24-27/40')
            if self.path == '/media/1':
                return self.send(206, b'ABCD', 'bytes 0-3/40')
            if self.path == '/media/2':
                return self.send(200, b'ABCD')
            if self.path == '/media/3':
                return self.send(302, location='/media/0')
            raise ValueError()
        self.check()
        assert self.path == '/api/v2/pins/3345678901?code=B9ZZ'
        self.server.polls += 1
        if self.server.polls == 1:
            self.send(200, b'{"code":"B9ZZ","id":3345678901,"authToken":null}')
        else:
            self.send(200, b'{"code":"B9ZZ","id":3345678901,"authToken":"example"}')


if __name__ == '__main__':
    with ThreadingHTTPServer(('127.0.0.1', 0), Handler) as server, ThreadingHTTPServer(('127.0.0.1', 0), Handler) as local:
        local.stops = []
        server.stops = []
        threading.Thread(target=local.serve_forever, daemon=True).start()
        server.polls = 0
        server.ranges = []
        ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        ctx.minimum_version = ssl.TLSVersion.TLSv1_2
        ctx.load_cert_chain('root.pem', 'key.pem')
        server.socket = ctx.wrap_socket(server.socket, server_side=True)
        threading.Thread(target=server.serve_forever, daemon=True).start()
        try:
            subprocess.run(['./transport', f'https://localhost:{server.server_port}',
                            f'http://127.0.0.1:{local.server_port}'],
                           check=True, timeout=35)
            assert local.stops == ["video"] and sorted(server.stops) == ["plex", "video"], (local.stops, server.stops)
            assert server.polls == 2
            assert server.ranges == [f'/media/{i}' for i in range(7)]
        finally:
            local.shutdown()
            server.shutdown()
