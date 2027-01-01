"""Serve private local fixtures over TLS and check exact TS packet publication."""
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path
import ssl
import subprocess
import sys
import tempfile
import threading
import time


data = (b"\x47\x01\x02\x10" + b"\0" * 184) * 222


class Stream(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def do_GET(self):
        assert not self.headers.get("Authorization")
        self.send_response(302 if self.path == "/redirect" else 200)
        payload = data
        if self.path.endswith(".m3u8"):
            first, ended = 15, True
            entries = ["one.ts", "/two.ts"]
            prefix = ""
            if self.path in ("/live.m3u8", "/gap.m3u8"):
                if self.path not in self.server.seen:
                    self.server.seen.add(self.path)
                    ended = False
                else:
                    first = 16 if self.path == "/live.m3u8" else 18
                    entries = ["two.ts", "three.ts"]
            elif self.path == "/cross.m3u8":
                entries = ["https://other.invalid/part.ts"]
            elif self.path == "/locked.m3u8":
                prefix = '#EXT-X-KEY:METHOD=AES-128,URI="unavailable"\n'
            elif self.path == "/stall.m3u8":
                entries = ["one.ts", "wait.ts"]
            elif self.path == "/incomplete.m3u8":
                entries = ["one.ts", "partial.ts"]
            payload = (f"#EXTM3U\n#EXT-X-TARGETDURATION:1\n#EXT-X-MEDIA-SEQUENCE:{first}\n" +
                       prefix + "".join("#EXTINF:1.0,\n" + uri + "\n" for uri in entries) +
                       ("#EXT-X-ENDLIST\n" if ended else "")).encode()
            if self.path == "/duration.m3u8":
                payload = payload.replace(b"TARGETDURATION:1", b"TARGETDURATION:31").replace(b"EXTINF:1.0", b"EXTINF:30.5")
        if self.path == "/bad":
            payload = data[:1880] + b"\0" * 188
        if self.path in ("/partial", "/partial.ts"):
            payload = data[:-1]
        if self.path == "/redirect":
            self.send_header("Location", "/normal")
        if self.path in ("/chunked", "/two.ts"):
            self.send_header("Transfer-Encoding", "chunked")
            self.end_headers()
            for i in range(0, len(payload), 977):
                block = payload[i:i + 977]
                self.wfile.write(f"{len(block):x}\r\n".encode() + block + b"\r\n")
            self.wfile.write(b"0\r\n\r\n")
        else:
            self.send_header("Content-Length", str(len(payload)))
            self.end_headers()
            if self.path == "/slow":
                self.wfile.write(payload[:4096])
                time.sleep(0.65)
                self.wfile.write(payload[4096:])
                return
            if self.path == "/wait.ts":
                self.wfile.write(payload[:4096])
                self.server.paused.touch()
                self.connection.settimeout(3)
                try:
                    self.connection.recv(1)
                except OSError:
                    pass
                self.close_connection = True
                return
            self.wfile.write(payload)


def main():
    binary = Path(sys.argv[1]).resolve()
    with tempfile.TemporaryDirectory() as tmp, HTTPServer(("127.0.0.1", 0), Stream) as server:
        directory = Path(tmp)
        subprocess.run(["openssl", "req", "-newkey", "rsa:2048", "-nodes", "-x509", "-days", "1",
                        "-subj", "/CN=localhost", "-addext", "subjectAltName=DNS:localhost",
                        "-keyout", "key.pem", "-out", "cert.pem"], cwd=directory, check=True, stderr=subprocess.PIPE)
        context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        context.minimum_version = ssl.TLSVersion.TLSv1_2
        context.load_cert_chain(directory / "cert.pem", directory / "key.pem")
        server.socket = context.wrap_socket(server.socket, server_side=True)
        server.seen = set()
        server.paused = directory / "paused"
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            for mode in ("normal", "slow", "chunked", "redirect", "bad", "partial", "mismatch",
                         "vod.m3u8", "live.m3u8", "gap.m3u8", "locked.m3u8", "incomplete.m3u8", "cross.m3u8", "duration.m3u8", "stall.m3u8"):
                host = "127.0.0.1" if mode == "mismatch" else "localhost"
                output = directory / (mode + ".ts")
                subprocess.run([binary, f"{host}:{server.server_port}", "/" + mode, output],
                               cwd=directory, timeout=12, check=True)
                assert not Path(str(output) + ".part").exists()
                if mode in ("normal", "slow", "chunked", "vod.m3u8", "live.m3u8", "duration.m3u8", "stall.m3u8"):
                    assert output.read_bytes() == data * {"vod.m3u8": 2, "live.m3u8": 3}.get(mode, 1)
                else:
                    assert not output.exists(), mode
        finally:
            server.shutdown()
            thread.join()
        print("Local recording TLS, HLS VOD, live and stalled segment stop, sequence gaps, keys, chunked and fixed TS, invalid body, redirect and cleanup passed")


if __name__ == "__main__":
    main()
