# SPDX-License-Identifier: GPL-3.0-or-later
"""Local playback control for a GBM Kodi installation with CB1/DVBridge."""

import fcntl
import json
import logging
import os
from pathlib import Path
import socket
import stat
import time
from urllib.parse import unquote, urlsplit

import xbmc
import xbmcgui

from drm_output import DrmOutput

SOCKET_NAME = "pleazyng-native-hdmi.sock"
MAX_REQUEST = 65536
PROTOCOL = 1


class Playback(xbmc.Player):
    def __init__(self):
        super().__init__()
        self.started = False
        self.result = None

    def onAVStarted(self):
        self.started = True

    def onPlayBackEnded(self):
        self.result = "ended"

    def onPlayBackStopped(self):
        self.result = "stopped"

    def onPlayBackError(self):
        self.result = "failed"


def reply(connection, **fields):
    connection.sendall(json.dumps(fields, separators=(",", ":")).encode() + b"\n")


def receive(connection):
    data = bytearray()
    while b"\n" not in data:
        chunk = connection.recv(min(8192, MAX_REQUEST + 1 - len(data)))
        if not chunk:
            return None
        data.extend(chunk)
        if len(data) > MAX_REQUEST:
            return None
    return json.loads(data.partition(b"\n")[0])


def resource(value):
    if not isinstance(value, str):
        return None
    uri = urlsplit(value)
    # App-originated network streams go through the app's credential-hiding
    # loopback proxy. Never pass a Kodi builtin, plugin URL or remote URL here.
    if (
        uri.scheme == "http" and uri.hostname == "127.0.0.1" and uri.port
        and uri.username is None and uri.password is None and uri.path.startswith("/r/")
    ):
        return value
    if uri.scheme == "file" and not uri.netloc and uri.path.startswith("/"):
        return unquote(uri.path)
    return None


def play(connection, request, monitor, drm):
    source = resource(request.get("source"))
    if xbmc.Player().isPlaying():
        reply(connection, event="unavailable")
        return
    return_to_desktop = request.get("returnToDesktop") is True
    # A compositor/X11-backed Kodi instance cannot control the HDMI connector.
    previous = drm.state()
    if source is None or not previous or any(previous.values()):
        try:
            reply(connection, event="unavailable")
        finally:
            if return_to_desktop:
                xbmc.executebuiltin("Quit")
        return

    item = xbmcgui.ListItem(path=source)
    start_ms = request.get("startMs")
    if type(start_ms) is int and start_ms > 0:
        item.setProperty("StartOffset", str(start_ms / 1000))
    requested_subs = request.get("subtitles", [])
    if isinstance(requested_subs, list):
        item.setSubtitles([path for value in requested_subs[:32] if (path := resource(value)) is not None])

    player = Playback()
    position = duration = None
    native_connector = None
    # Use a new session's connector transition as proof of native output.
    # The DRM atomic state proves what reached the driver, not TV-visible pixels.
    startup_deadline = time.monotonic() + 24
    lost_since = None
    progress_at = 0
    connection.settimeout(0.15)
    try:
        player.play(source, item)
        while not monitor.abortRequested():
            if player.result is not None:
                verdict = player.result if native_connector is not None else "unavailable"
                if verdict == "ended" and lost_since is not None:
                    verdict = "failed"
                reply(connection, event=verdict, positionMs=position, durationMs=duration)
                return
            now = time.monotonic()
            active = []
            if player.started and player.isPlayingVideo():
                active = [(name, mode) for name, mode in drm.state().items() if mode and name in previous]
            if len(active) == 1 and (native_connector is None or active[0][0] == native_connector):
                if native_connector is None:
                    native_connector, mode = active[0]
                    reply(connection, event="native", connector=native_connector, mode=mode)
                lost_since = None
                try:
                    position = round(player.getTime() * 1000)
                    duration = round(player.getTotalTime() * 1000)
                except (RuntimeError, ValueError, OverflowError):
                    # Position may be unavailable at a seek or terminal callback.
                    pass
                if now >= progress_at:
                    reply(connection, event="progress", positionMs=position, durationMs=duration)
                    progress_at = now + 1
            elif native_connector is not None:
                # A dropped video track also invalidates the display route,
                # even when Kodi is still playing audio and KMS retains DV.
                if lost_since is None:
                    lost_since = now
                elif now - lost_since >= 2:
                    reply(connection, event="failed", positionMs=position, durationMs=duration)
                    return
            if native_connector is None and now >= startup_deadline:
                reply(connection, event="unavailable")
                return
            try:
                # The app never sends more than the request. EOF means it
                # canceled its attempt or process, so release the picture.
                if connection.recv(1) == b"":
                    return
            except socket.timeout:
                pass
    finally:
        if player.result not in ("stopped", "ended"):
            player.stop()
        if return_to_desktop:
            xbmc.executebuiltin("Quit")


def serve():
    if os.getenv("PLEAZYNG_CB1_SESSION") != "1":
        return
    runtime = os.getenv("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}"
    root = Path(runtime)
    owner = root.stat()
    if owner.st_uid != os.getuid() or stat.S_IMODE(owner.st_mode) & 0o077:
        return
    socket_path = root / SOCKET_NAME
    lock_path = root / (SOCKET_NAME + ".lock")
    lock_fd = os.open(lock_path, os.O_CREAT | os.O_RDWR | os.O_CLOEXEC | os.O_NOFOLLOW, 0o600)
    with os.fdopen(lock_fd):
        try:
            fcntl.flock(lock_fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            return
        drm = DrmOutput()
        monitor = xbmc.Monitor()
        socket_path.unlink(missing_ok=True)
        try:
            with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as listener:
                listener.bind(str(socket_path))
                socket_path.chmod(0o600)
                listener.listen(1)
                listener.settimeout(0.25)
                while not monitor.abortRequested():
                    try:
                        connection, _ = listener.accept()
                    except socket.timeout:
                        continue
                    with connection:
                        connection.settimeout(2)
                        try:
                            request = receive(connection)
                            if not isinstance(request, dict) or request.get("version") != PROTOCOL:
                                continue
                            if request.get("probe") is True:
                                reply(connection, event="ready" if drm.state() else "unavailable")
                            elif request.get("cancel") is True:
                                if request.get("returnToDesktop") is True and not xbmc.Player().isPlaying():
                                    xbmc.executebuiltin("Quit")
                            else:
                                play(connection, request, monitor, drm)
                        except (OSError, ValueError, RuntimeError):
                            # Do not record authenticated source paths or peer bytes.
                            logging.getLogger(__name__).debug("Native HDMI session disconnected or refused")
        finally:
            socket_path.unlink(missing_ok=True)


if __name__ == "__main__":
    serve()
