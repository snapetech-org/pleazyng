"""Run the Switch audio controls and feed transfer against a disposable HTTPS origin."""
import http.server
import os
from pathlib import Path
import ssl
import subprocess
import sys
import tempfile
import threading


class Origin(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        assert not any(self.headers.get(k) for k in ("Cookie", "Authorization", "Referer"))
        if self.path == "/feed.xml":
            body = b"""<rss><channel>
            <item><title>A &amp; B</title><enclosure url="episode.mp3" type="audio/mpeg"/></item>
            <item><title><![CDATA[Broken]]></title><enclosure url="short.mp3" /></item>
            <item><enclosure url="wrong.mp3" /></item>
            <item><enclosure url="stop.mp3" /></item>
            <item><enclosure url="http://example.com/unsafe.mp3"/></item>
            <item><enclosure url="file:///local.mp3" /></item>
            <item><enclosure url="image.png" type="image/png"/></item>
            </channel></rss>"""
            mime = "application/rss+xml"
        else:
            assert self.path in ("/episode.mp3", "/short.mp3", "/wrong.mp3", "/stop.mp3")
            body = b"ID3ok"
            mime = "text/html" if self.path == "/wrong.mp3" else "audio/mpeg"
        self.send_response(200)
        self.send_header("Content-Length", str(len(body) + int(self.path == "/short.mp3")))
        self.send_header("Content-Type", mime)
        self.end_headers()
        try:
            self.wfile.write(body)
        except (BrokenPipeError, ConnectionResetError):
            pass


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as folder, http.server.HTTPServer(("127.0.0.1", 0), Origin) as server:
        root = Path(folder)
        (root / "Audio").mkdir()
        cert = root / "cert.pem"
        key = root / "key.pem"
        subprocess.run(["openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-days", "1",
                        "-keyout", key, "-out", cert, "-subj", "/CN=localhost",
                        "-addext", "subjectAltName=IP:127.0.0.1"], check=True, stderr=subprocess.DEVNULL)
        ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        ctx.minimum_version = ssl.TLSVersion.TLSv1_2
        ctx.load_cert_chain(cert, key)
        server.socket = ctx.wrap_socket(server.socket, server_side=True)
        threading.Thread(target=server.serve_forever, daemon=True).start()
        try:
            subprocess.run([Path(sys.argv[1]).resolve(), f"https://127.0.0.1:{server.server_port}/feed.xml"],
                           cwd=root, check=True, timeout=20, env=dict(os.environ, PLZ_TEST_CA=str(cert)))
        finally:
            server.shutdown()
        assert len(list((root / "Audio").iterdir())) == 1
