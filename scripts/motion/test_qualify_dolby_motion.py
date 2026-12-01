import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import MagicMock, patch

from qualify_dolby_motion import capture, counted_fel_pass, dolby_vsif, hdmi_result, renderer_result


def packet(flag=2, oui=b"\x46\xd0\x00"):
    data = bytearray(b"\x81\x01\x1b\x00" + oui + bytes([flag]) + bytes(23))
    data[3] = -sum(data) % 256
    return bytes(data)


def uhd_sample(seconds):
    return {
        "seconds": seconds,
        "time-pos": seconds + 5,
        "pause": False,
        "video-params/w": 3840,
        "video-params/h": 2160,
        "frame-drop-count": 2,
        "vo-delayed-frame-count": 0,
        "vo-passes": True,
        "vf-metadata/plezyng-motion-clarity/pleazyng-frc-counts": f"{seconds * 20}/0",
    }


class DolbyMotionQualificationTest(unittest.TestCase):
    def test_validate_packet_structure_and_active_signal(self):
        data = packet()
        self.assertTrue(dolby_vsif(data))
        self.assertTrue(dolby_vsif(packet(flag=3)))
        self.assertFalse(dolby_vsif(packet(flag=1)))
        self.assertFalse(dolby_vsif(packet(oui=b"\x03\x0c\x00")))
        self.assertFalse(dolby_vsif(data[:-1]))
        self.assertFalse(dolby_vsif(data[:-1] + b"\x01"))

    def test_hdmi_capture_requires_coverage(self):
        self.assertEqual(hdmi_result(None, 10, 4)["status"], "unmeasured")
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "packets.csv"
            data = packet().hex()
            path.write_text(f"seconds,infoframe_hex\n0,{data}\n4,{data}\n8,{data}\n", encoding="utf-8")
            self.assertEqual(hdmi_result(path, 10, 4)["status"], "dolby-vsif-observed")
            self.assertEqual(hdmi_result(path, 20, 4)["status"], "incomplete")
            path.write_text(f"seconds,infoframe_hex\n0,{data}\n8,{data}\n", encoding="utf-8")
            self.assertEqual(hdmi_result(path, 8, 4)["status"], "incomplete")
            path.write_text(f"seconds,infoframe_hex\n0,{packet(flag=0).hex()}\n", encoding="utf-8")
            self.assertEqual(hdmi_result(path, 0, 4)["status"], "missing-dolby-vsif")

    def test_renderer_needs_sustained_activity_and_counter_evidence(self):
        samples = [uhd_sample(second) for second in range(0, 1201, 2)]
        for route in ("fel", "rpu"):
            self.assertEqual(renderer_result(samples, route, 2)["status"], "renderer-telemetry-pass")
        self.assertEqual(renderer_result(samples[:3], "rpu", 2)["status"], "incomplete")
        samples[-1]["frame-drop-count"] = 3
        self.assertEqual(renderer_result(samples, "fel", 2)["status"], "incomplete")
        samples[-1]["frame-drop-count"] = 2
        for sample in samples[20:40]:
            sample["vo-passes"] = False
        self.assertIn("synthesis evidence did not cover the playback interval", renderer_result(samples, "fel", 2)["issues"])

    def test_capture_reads_mpv_ipc_without_requesting_media_identity(self):
        player = MagicMock()
        response = player.makefile.return_value.__enter__.return_value
        commands = []

        def respond(batch):
            replies = [b'{"event":"file-loaded"}\n']
            for raw in batch.splitlines():
                request = json.loads(raw)
                commands.append(request["command"])
                property_name = request["command"][-1]
                data = {"redraw": [{"desc": "FEL motion synthesis"}]} if property_name == "vo-passes" else 0
                replies.append(
                    json.dumps({"error": "success", "data": data, "request_id": request["request_id"]}).encode()
                    + b"\n"
                )
            response.readline.side_effect = iter(replies)

        player.sendall.side_effect = respond
        with patch("qualify_dolby_motion.socket.socket") as create_socket:
            create_socket.return_value.__enter__.return_value = player
            samples = capture(Path("/tmp/mpv.sock"), 0.02, 0.01)
        self.assertGreaterEqual(len(samples), 2)
        self.assertTrue(all(sample["vo-passes"] for sample in samples))
        self.assertTrue(all(command[0] == "get_property" for command in commands))
        self.assertFalse(any(command[-1] in {"path", "media-title"} for command in commands))
        self.assertFalse(counted_fel_pass({"fresh": [{"desc": "HDR tone mapping"}]}))


if __name__ == "__main__":
    unittest.main()
