# SPDX-License-Identifier: GPL-3.0-or-later
"""Local TLS receiver and synthetic non-media bytes for the Cast sender."""
import http.client
import io
import json
import socket
import ssl
import struct
import subprocess
import sys
import tempfile
from urllib.parse import urlsplit


def varint(file):
    value = 0
    for shift in range(0, 28, 7):
        byte, = file.read(1)
        value |= (byte & 127) << shift
        if byte < 128:
            return value
    raise ValueError('length')


def message(reader):
    size, = struct.unpack('!I', reader.read(4))
    packet = io.BytesIO(reader.read(size))
    fields = {}
    while packet.tell() < size:
        field = varint(packet)
        value = varint(packet)
        fields[field >> 3] = packet.read(value).decode() if field & 7 else value
    assert fields[1] == fields[5] == 0
    return fields[2], fields[3], fields[4], json.loads(fields[6])


def encode(n):
    return bytes([n]) if n < 128 else bytes([128 | (n & 127)]) + encode(n >> 7)


def respond(sock, source, target, channel, body):
    def field(tag, data):
        data = data.encode()
        return bytes([tag]) + encode(len(data)) + data
    raw = (b'\x08\x00' + field(18, source) + field(26, target) + field(34, channel) +
           b'\x28\x00' + field(50, json.dumps(body)))
    sock.sendall(struct.pack('!I', len(raw)) + raw[:3])
    sock.sendall(raw[3:])


def read_url(url, mime):
    target = urlsplit(url)
    assert target.hostname == '127.0.0.1' and not target.query
    conn = http.client.HTTPConnection(target.hostname, target.port, timeout=4)
    conn.request('GET', target.path)
    response = conn.getresponse()
    assert response.status == 200 and response.getheader('Content-Type') == mime
    assert response.getheader('Access-Control-Allow-Origin') == '*'
    data = response.read().decode()
    assert 'private' not in data and 'secret' not in data and 'media.example' not in data
    conn.close()
    return data


def check_media(media, video, hls):
    assert media['metadata'] == (dict(metadataType=0, title='Episode 1') if video else
                                 dict(metadataType=3, title='Song "one"'))
    if video:
        track, = media['tracks']
        assert track['trackId'] == 1 and track['type'] == 'TEXT'
        assert '00:00:01.250 --> 00:00:02.250' in read_url(track['trackContentId'], 'text/vtt')
    if hls:
        mime = 'application/vnd.apple.mpegurl'
        assert media['contentType'] == mime
        master = read_url(media['contentId'], mime)
        variant = read_url(master.splitlines()[-1], mime)
        assert read_url(variant.splitlines()[2], 'video/mp2t') == 'synthetic-segment'
        return
    assert media['contentType'] == ('video/mp4' if video else 'audio/mpeg')
    target = urlsplit(media['contentId'])
    assert target.hostname == '127.0.0.1' and len(target.path) == 33 and not target.query
    for method, value, code, begin, end in [
        ('HEAD', '', 200, 0, 0), ('GET', 'bytes=10-29', 206, 10, 30),
        ('GET', 'bytes=-12', 206, 1099988, 1100000), ('GET', 'bytes=1100000-', 416, 0, 0),
        ('GET', '', 200, 0, 1100000),
    ]:
        conn = http.client.HTTPConnection(target.hostname, target.port, timeout=4)
        conn.request(method, target.path, headers={'Range': value} if value else {})
        response = conn.getresponse()
        assert response.status == code
        assert response.read() == bytes(i % 251 for i in range(begin, end))
        conn.close()
    with socket.create_connection((target.hostname, target.port), timeout=2) as bad:
        bad.sendall(b'GET /wrong HTTP/1.1\r\n\r\n')
        assert bad.recv(1) == b''


def serve(sock, video, hls):
    actions = []
    with sock.makefile('rb') as reader:
        while True:
            sender, dst, ns, data = message(reader)
            kind = data['type']
            if kind == 'CONNECT':
                assert dst in ('receiver-0', 'transport')
                continue
            if kind == 'PING':
                respond(sock, dst, sender, ns, {'type': 'PONG'})
                continue
            rid = data['requestId']
            if ns.endswith('.receiver'):
                assert dst == 'receiver-0' and kind in ('GET_STATUS', 'LAUNCH')
                apps = []
                if kind == 'LAUNCH':
                    assert data['appId'] == 'CC1AD845'
                    apps = [dict(appId=data['appId'], transportId='transport', sessionId='application')]
                respond(sock, dst, sender, ns, dict(type='RECEIVER_STATUS', requestId=rid, status=dict(applications=apps)))
                continue
            assert ns.endswith('.media') and dst == 'transport'
            if kind == 'LOAD':
                media = data['media']
                assert data['autoplay'] == (not hls)
                if video:
                    assert data['activeTrackIds'] == [1]
                check_media(media, video, hls)
                position = data['currentTime']
                assert position == (314.5 if video else 1.25)
                state = 'PAUSED' if hls else 'PLAYING'
            else:
                assert data['mediaSessionId'] == 42
            if kind == 'EDIT_TRACKS_INFO':
                assert hls and data['activeTrackIds'] == []
            if kind == 'PAUSE':
                state = 'PAUSED'
            if kind == 'SEEK':
                position = data['currentTime']
            if kind == 'PLAY':
                state = 'PLAYING'
            if kind != 'GET_STATUS':
                actions.append(kind)
            if kind == 'STOP':
                assert actions == ['LOAD', 'EDIT_TRACKS_INFO' if hls else 'PAUSE', 'SEEK', 'PLAY', 'STOP']
                return
            status = dict(media=media, currentTime=position, mediaSessionId=42, playerState=state)
            if kind == 'LOAD':
                respond(sock, dst, sender, ns, dict(type='MEDIA_STATUS', requestId=rid,
                                                      status=[dict(status, playerState='BUFFERING')]))
                rid = 0
                del status['media']
            respond(sock, dst, sender, ns, dict(type='MEDIA_STATUS', requestId=rid, status=[status]))


with tempfile.TemporaryDirectory() as folder, socket.socket() as listener:
    listener.bind(('127.0.0.1', 0))
    listener.listen()
    listener.settimeout(6)
    context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    context.minimum_version = ssl.TLSVersion.TLSv1_2
    subprocess.run(['openssl', 'req', '-x509', '-nodes', '-newkey', 'rsa:2048', '-days', '1', '-subj',
                    '/CN=Test', '-keyout', 'key', '-out', 'cert'], cwd=folder, stderr=subprocess.PIPE, check=True)
    context.load_cert_chain(folder + '/cert', folder + '/key')
    for video, hls in ((False, False), (True, False), (True, True)):
        args = [sys.argv[1], str(listener.getsockname()[1])]
        if video:
            args.append('hls' if hls else 'video')
        with subprocess.Popen(args) as sender:
            with listener.accept()[0] as raw, context.wrap_socket(raw, server_side=True) as conn:
                conn.settimeout(6)
                serve(conn, video, hls)
            assert sender.wait(timeout=4) == 0
    print('Audio and video Cast launch, TLS, resume, byte ranges, revocation and transport passed')
