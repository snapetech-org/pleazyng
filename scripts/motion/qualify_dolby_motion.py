#!/usr/bin/env python3
"""Record mpv motion telemetry and validate an independent HDMI analyzer capture."""

import argparse
import csv
import json
import math
from pathlib import Path
import socket
import time


PROPERTIES = (
    "pause",
    "time-pos",
    "current-vo",
    "video-params/w",
    "video-params/h",
    "video-out-params/gamma",
    "estimated-vf-fps",
    "display-fps",
    "frame-drop-count",
    "vo-delayed-frame-count",
    "avsync",
    "vo-passes",
    "vf-metadata/plezyng-motion-clarity/pleazyng-frc-counts",
    "vf-metadata/plezyng-motion-clarity/pleazyng-frc-dovi",
)


def number(value):
    return type(value) in (float, int) and math.isfinite(value)


def capture(socket_path, duration, interval):
    with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as player:
        player.settimeout(5)
        player.connect(str(socket_path))
        with player.makefile("rb") as response:
            started = time.monotonic()
            samples = []
            request_id = 0
            while True:
                captured = time.monotonic() - started
                requested = {request_id + i: key for i, key in enumerate(PROPERTIES)}
                request_id += len(requested)
                player.sendall(
                    b"".join(
                        json.dumps({"command": ["get_property", key], "request_id": ident}).encode() + b"\n"
                        for ident, key in requested.items()
                    )
                )
                sample = {"seconds": captured}
                while requested:
                    line = response.readline(1_048_577)
                    if not line or len(line) > 1_048_576:
                        raise ValueError("incomplete or oversized mpv response")
                    reply = json.loads(line)
                    key = requested.pop(reply.get("request_id"), None)
                    if key is not None:
                        data = reply.get("data") if reply.get("error") == "success" else None
                        sample[key] = counted_fel_pass(data) if key == "vo-passes" else data
                samples.append(sample)
                if captured >= duration:
                    return samples
                time.sleep(max(0, min(interval, duration - captured) - (time.monotonic() - started - captured)))


def generated_count(sample):
    counts = sample.get(PROPERTIES[-2])
    if not isinstance(counts, str):
        return None
    generated, _, held = counts.partition("/")
    return int(generated) if generated.isascii() and generated.isdecimal() and held.isascii() and held.isdecimal() else None


def counted_fel_pass(passes):
    return isinstance(passes, dict) and any(
        "FEL motion synthesis" in str(render_pass.get("desc", ""))
        for frame in passes.values()
        if isinstance(frame, list)
        for render_pass in frame
        if isinstance(render_pass, dict)
    )


def renderer_result(samples, engine, interval):
    first, last = samples[0], samples[-1]
    elapsed = last["seconds"] - first["seconds"]
    positions = [sample.get("time-pos") for sample in samples]
    if not all(number(value) for value in positions):
        played = None
    else:
        played = positions[-1] - positions[0]
    issues = []
    if elapsed < 1200:
        issues.append("less than 20 minutes sampled")
    if any(sample.get("pause") is not False for sample in samples):
        issues.append("playback was paused or unavailable")
    if any(
        (sample.get("video-params/w"), sample.get("video-params/h")) not in ((3840, 2160), (4096, 2160))
        for sample in samples
    ):
        issues.append("UHD source dimensions were not stable")
    if played is None or abs(played - elapsed) > max(2, interval):
        issues.append("source clock did not advance at playback speed")
    if played is not None and any(
        not 0 <= b_pos - a_pos <= (b["seconds"] - a["seconds"]) + max(2, interval)
        for a, b, a_pos, b_pos in zip(samples, samples[1:], positions, positions[1:])
    ):
        issues.append("position discontinuity")
    if any(b["seconds"] - a["seconds"] > interval * 2 for a, b in zip(samples, samples[1:])):
        issues.append("telemetry gap")
    if engine == "fel":
        observed = [sample["seconds"] for sample in samples if sample.get("vo-passes") is True]
    else:
        counts = [generated_count(sample) for sample in samples]
        observed = [
            sample["seconds"]
            for sample, a, b in zip(samples[1:], counts, counts[1:])
            if a is not None and b is not None and b > a
        ]
    if not observed:
        issues.append("generated frames not observed")
    anchors = [first["seconds"], *observed, last["seconds"]]
    if any(b - a > max(10, interval * 2) for a, b in zip(anchors, anchors[1:])):
        issues.append("synthesis evidence did not cover the playback interval")
    counters = {}
    for key in ("frame-drop-count", "vo-delayed-frame-count"):
        values = [sample.get(key) for sample in samples]
        if all(type(value) is int and value >= 0 for value in values) and values == sorted(values):
            counters[key] = values[-1] - values[0]
        else:
            counters[key] = None
        if counters[key] != 0:
            issues.append(f"{key} increased, reset, or unavailable")
    return {
        "status": "renderer-telemetry-pass" if not issues else "incomplete",
        "elapsed_seconds": elapsed,
        "media_seconds": played,
        "samples_with_synthesis_evidence": len(observed),
        "counter_deltas": counters,
        "issues": issues,
    }


def dolby_vsif(packet):
    """Match a checksummed HDMI vendor InfoFrame carrying the Dolby OUI."""
    if len(packet) < 8 or packet[0:2] != b"\x81\x01":
        return False
    payload_length = packet[2]
    return (
        4 <= payload_length <= 27
        and len(packet) == 4 + payload_length
        and sum(packet) % 256 == 0
        and packet[4:7] == b"\x46\xd0\x00"
        and bool(packet[7] & 0x02)
    )


def hdmi_result(path, elapsed, maximum_gap):
    if path is None:
        return {"status": "unmeasured"}
    timestamps = []
    with path.open(newline="", encoding="utf-8") as stream:
        for row in csv.DictReader(stream):
            timestamp = float(row["seconds"])
            if not number(timestamp) or timestamp < 0 or (timestamps and timestamp <= timestamps[-1]):
                raise ValueError("HDMI capture timestamps must be nonnegative, finite and strictly increasing")
            packet = bytes.fromhex(row["infoframe_hex"])
            if not dolby_vsif(packet):
                return {"status": "missing-dolby-vsif", "seconds": timestamp}
            timestamps.append(timestamp)
    if (
        not timestamps or timestamps[0] > maximum_gap or timestamps[-1] < elapsed - maximum_gap
        or any(b - a > maximum_gap for a, b in zip(timestamps, timestamps[1:]))
    ):
        return {"status": "incomplete", "packet_samples": len(timestamps)}
    return {"status": "dolby-vsif-observed", "packet_samples": len(timestamps)}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("socket", type=Path, help="mpv JSON IPC socket")
    parser.add_argument("--engine", choices=("fel", "rpu"), required=True)
    parser.add_argument("--seconds", type=float, default=1200)
    parser.add_argument("--interval", type=float, default=2)
    parser.add_argument("--hdmi-capture", type=Path, help="analyzer CSV with seconds,infoframe_hex columns")
    args = parser.parse_args()
    if not number(args.seconds) or args.seconds <= 0:
        parser.error("seconds must be positive and finite")
    if not 0.25 <= args.interval <= 2:
        parser.error("interval must be between 0.25 and 2 seconds")
    try:
        samples = capture(args.socket, args.seconds, args.interval)
        renderer = renderer_result(samples, args.engine, args.interval)
        hdmi = hdmi_result(args.hdmi_capture, renderer["elapsed_seconds"], args.interval * 2)
    except (OSError, ValueError, KeyError) as error:
        parser.exit(2, f"capture failed: {error}\n")
    print(json.dumps({"renderer": renderer, "hdmi": hdmi, "telemetry": samples}, indent=2, allow_nan=False))
    return 0 if renderer["status"] == "renderer-telemetry-pass" and hdmi["status"] == "dolby-vsif-observed" else 1


if __name__ == "__main__":
    raise SystemExit(main())
