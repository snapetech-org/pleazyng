# SPDX-License-Identifier: GPL-3.0-or-later
import json
from pathlib import Path
from tempfile import TemporaryDirectory
import socket
import sys
import types
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).parent / "service.pleazyng.nativehdmi"))


class FakePlayer:
    instance = None

    def isPlaying(self):
        return False

    def play(self, source, item):
        FakePlayer.instance = self
        self.source = source
        self.onAVStarted()

    def isPlayingVideo(self):
        return True

    def getTime(self):
        return 15

    def getTotalTime(self):
        return 60

    def stop(self):
        self.onPlayBackStopped()


class FakeListItem:
    def __init__(self, path):
        self.path = path
        self.properties = {}

    def setProperty(self, name, value):
        self.properties[name] = value

    def setSubtitles(self, values):
        self.subtitles = values


with patch.dict(sys.modules, {
    "xbmc": types.SimpleNamespace(Player=FakePlayer, executebuiltin=lambda _: None),
    "xbmcgui": types.SimpleNamespace(ListItem=FakeListItem),
}):
    import service
    from drm_output import DrmOutput, STANDARD_DV, PLAYER_LED_DV


class Connector:
    def __init__(self, *signals):
        self._signals = iter(signals)
        self._last = {}

    def state(self):
        self._last = next(self._signals, self._last)
        return self._last


class Connection:
    def __init__(self, terminal="ended"):
        self.events = []
        self.terminal = terminal

    def sendall(self, message):
        self.events.append(json.loads(message))

    def settimeout(self, _):
        pass

    def recv(self, _):
        if self.terminal == "ended":
            FakePlayer.instance.onPlayBackEnded()
        elif self.terminal == "failed":
            FakePlayer.instance.onPlayBackError()
        else:
            return b""
        raise socket.timeout()


class HdmiBridgeTest(unittest.TestCase):
    def setUp(self):
        self.monitor = types.SimpleNamespace(abortRequested=lambda: False)
        self.request = {"source": "http://127.0.0.1:4321/r/id", "startMs": 10000}

    def test_reports_native_only_after_new_connector_commit(self):
        connection = Connection()
        service.play(connection, self.request, self.monitor, Connector({"card0-HDMI-A-1": None}, {"card0-HDMI-A-1": "tv-led"}))
        self.assertEqual([event["event"] for event in connection.events], ["native", "progress", "ended"])
        self.assertEqual(connection.events[0]["mode"], "tv-led")
        self.assertEqual(connection.events[-1]["positionMs"], 15000)
        self.assertEqual(connection.events[-1]["durationMs"], 60000)

    def test_player_led_is_reported_separately(self):
        connection = Connection()
        service.play(connection, self.request, self.monitor, Connector({"card0-HDMI-A-1": None}, {"card0-HDMI-A-1": "player-led"}))
        self.assertEqual(connection.events[0]["mode"], "player-led")

    def test_server_or_kodi_fallback_is_never_reported_as_native(self):
        connection = Connection()
        service.play(connection, self.request, self.monitor, Connector({"card0-HDMI-A-1": None}))
        self.assertEqual([event["event"] for event in connection.events], ["unavailable"])

    def test_disconnected_client_stops_the_owned_playback(self):
        connection = Connection(terminal="disconnected")
        service.play(connection, self.request, self.monitor, Connector({"card0-HDMI-A-1": None}, {"card0-HDMI-A-1": "tv-led"}))
        self.assertEqual(FakePlayer.instance.result, "stopped")

    def test_existing_dolby_vision_state_cannot_verify_another_source(self):
        connection = Connection()
        service.play(connection, self.request, self.monitor, Connector({"card0-HDMI-A-1": "tv-led"}))
        self.assertEqual(connection.events, [{"event": "unavailable"}])

    def test_rejected_owned_session_returns_to_desktop(self):
        with patch.object(service.xbmc, "executebuiltin") as command:
            service.play(
                Connection(),
                {**self.request, "returnToDesktop": True},
                self.monitor,
                Connector({"card0-HDMI-A-1": "tv-led"}),
            )
        command.assert_called_once_with("Quit")

    def test_another_connector_does_not_keep_a_verified_session_alive(self):
        connection = Connection()
        with patch.object(connection, "recv", side_effect=socket.timeout), patch.object(
            service.time, "monotonic", side_effect=[0, 0, 1, 3]
        ):
            service.play(
                connection,
                self.request,
                self.monitor,
                Connector(
                    {"card0-HDMI-A-1": None, "card0-HDMI-A-2": None},
                    {"card0-HDMI-A-1": "tv-led"},
                    {"card0-HDMI-A-2": "tv-led"},
                ),
            )
        self.assertEqual([event["event"] for event in connection.events], ["native", "progress", "failed"])

    def test_dropped_video_reopens_at_last_verified_position(self):
        connection = Connection()
        with patch.object(connection, "recv", side_effect=socket.timeout), patch.object(
            service.time, "monotonic", side_effect=[0, 0, 1, 3]
        ), patch.object(
            FakePlayer, "isPlayingVideo", side_effect=[True, False, False]
        ):
            service.play(
                connection, self.request, self.monitor,
                Connector({"card0-HDMI-A-1": None}, {"card0-HDMI-A-1": "tv-led"}),
            )
        self.assertEqual(
            connection.events[-1],
            {"event": "failed", "positionMs": 15000, "durationMs": 60000},
        )

    def test_bad_hdmi_link_rejects_retained_mode_properties(self):
        with TemporaryDirectory() as root:
            sysfs = Path(root)
            (sysfs / "card0-HDMI-A-1").mkdir()
            drm = DrmOutput(sysfs=sysfs)
            for props in ({STANDARD_DV: 1}, {PLAYER_LED_DV: 2}):
                values = {**props, "CRTC_ID": 42, "link-status": 1}
                with patch.object(drm, "_properties", return_value=values):
                    self.assertEqual(drm.state(), {"card0-HDMI-A-1": None})

    def test_network_source_must_be_an_opaque_loopback_resource(self):
        self.assertIsNone(service.resource("https://server.invalid/episode"))
        self.assertIsNone(service.resource("http://127.0.0.1:1234@server.invalid/r/id"))
        self.assertIsNone(service.resource("plugin://script.foo/"))
        self.assertEqual(service.resource("file:///mnt/Media/Episode%201.mkv"), "/mnt/Media/Episode 1.mkv")


if __name__ == "__main__":
    unittest.main()
