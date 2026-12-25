# SPDX-License-Identifier: GPL-3.0-or-later
"""Independent loopback OpenWatchParty peer. No public room or service account."""
import base64
import hashlib
import json
import socket
import ssl
import struct
import subprocess
import sys
import time


def frame(data, op=0x81):
    size = len(data)
    return bytes([op]) + (bytes([size]) if size < 126 else struct.pack('!BH', 126, size)) + data


def read_frame(stream):
    first, length = stream.read(2)
    assert first in (0x81, 0x88, 0x8A) and length & 128
    length &= 127
    if length == 126:
        length, = struct.unpack('!H', stream.read(2))
    assert length != 127
    mask = stream.read(4)
    data = bytes(b ^ mask[i % 4] for i, b in enumerate(stream.read(length)))
    assert b'private' not in data and b'jellyfin' not in data and b'http' not in data
    return first, data


def clock():
    return int(time.monotonic() * 1000) + 45000


def run(sock, operation):
    with sock.makefile('rb') as stream:
        assert stream.readline() == b'GET /test/v1/ws HTTP/1.1\r\n'
        headers = {}
        while (line := stream.readline()) != b'\r\n':
            key, value = line.decode().split(':', 1)
            headers[key.lower()] = value.strip()
        key = headers['sec-websocket-key'] + '258EAFA5-E914-47DA-95CA-C5AB0DC85B11'
        accept = base64.b64encode(hashlib.sha1(key.encode(), usedforsecurity=False).digest())
        sock.sendall(b'HTTP/1.1 101 Switching Protocols\r\nUpgrade: WebSocket\r\n'
                     b'Connection: keep-alive, Upgrade\r\nSec-WebSocket-Accept: ' + accept + b'\r\n\r\n')

        def send(**fields):
            sock.sendall(frame(json.dumps(fields).encode()))

        def expect(kind):
            while True:
                op, data = read_frame(stream)
                if op == 0x8A:
                    assert data == b'echo'
                    continue
                msg = json.loads(data)
                if msg['type'] == 'ping':
                    send(type='pong', id=msg['id'], serverTime=clock())
                elif msg['type'] == 'status':
                    assert msg['epoch'] in (0, 1) and msg['offsetMs'] == 0
                    if msg['player'] == 'ready':
                        assert msg['match'] == dict(state='matched', deltaMs=0)
                else:
                    assert msg['type'] == kind, (msg['type'], kind)
                    return msg

        hello = expect(operation)
        if operation == 'resume':
            assert hello == dict(type='resume', code='ABC234', peerId='self', token='a' * 43)
        else:
            assert hello['client'].startswith('Pleazyng-PS5/') and hello['name'] == ('Host' if operation == 'create' else 'Guest')
            if operation == 'join':
                assert hello['code'] == 'ABC234'
        hosting = operation == 'create'
        guests = [dict(peerId=peer, name=peer, host=host, connected=True, client='Test/1',
                       player='idle', offsetMs=0, match=None) for peer, host in [('self', hosting), ('other', not hosting)]]
        room = dict(rev={'create': 1, 'resume': 7, 'join': 8}[operation], code='ABC234',
                    epoch=0 if hosting else 1, phase='idle' if hosting else 'paused',
                    positionMs=0 if hosting else 73000, atMs=clock(), rate=1.0, control='host',
                    locked=False, waitingOn=[], participants=guests)
        media = dict(kind='movie', year=2024, title='Movie', durationMs=1800000)
        joined = json.dumps(dict(type='joined', code='ABC234', you=dict(peerId='self', token='a' * 43),
                                 serverTime=clock(), room=room, media=None if hosting else media)).encode()
        # Fragment across TLS records and interleave a control frame.
        sock.sendall(frame(joined[:61], 1) + frame(b'echo', 0x89) + frame(joined[61:], 0x80))
        if not hosting:
            expect('leave')
            return
        assert expect('lock')['locked'] is True
        room.update(rev=2, locked=True)
        send(type='room', **room)
        assert expect('setMedia') == dict(type='setMedia', media=media, positionMs=0)
        room.update(rev=3, phase='paused', epoch=1)
        send(type='room', media=media, **room)
        expect('play')
        room.update(rev=4, phase='playing', atMs=clock() + 100)
        send(type='room', **room)
        assert expect('seek')['positionMs'] == 73000
        room.update(rev=5, positionMs=73000, atMs=clock())
        send(type='room', **room)
        assert 73000 <= expect('pause')['positionMs'] < 74000
        room.update(rev=6, phase='paused')
        send(type='room', **room)
        room.update(rev=4, phase='playing', positionMs=0)
        send(type='room', **room)
        time.sleep(0.35)  # Drop the TLS connection without a room close.


if __name__ == '__main__':
    ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    ctx.minimum_version = ssl.TLSVersion.TLSv1_2
    ctx.load_cert_chain('root.pem', 'key.pem')
    with socket.socket() as listener:
        listener.bind(('127.0.0.1', 0))
        listener.settimeout(13)
        listener.listen()
        server = f'https://localhost:{listener.getsockname()[1]}/test'
        with subprocess.Popen([sys.argv[1], 'room', server]) as client:
            try:
                for operation in ['create', 'resume', 'join']:
                    conn, _ = listener.accept()
                    conn.settimeout(8)
                    with ctx.wrap_socket(conn, server_side=True) as sock:
                        run(sock, operation)
                assert client.wait(timeout=8) == 0
            finally:
                if client.poll() is None:
                    client.terminate()
