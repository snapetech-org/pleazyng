#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Build, serve or check a Pleazyng hardware test kit. No account required."""
import argparse
import hashlib
import http.server
import json
import re
import shutil
import ssl
import threading
import time
import subprocess
import tempfile
import sys
import zipfile
from pathlib import Path
from urllib.parse import urlsplit

HERE = Path(__file__).resolve().parent
# Run each route independently. A negative capability check is a useful result,
# but can never qualify the feature as working.
CASES = {
    "startup": "Cold start, controller/remote navigation, settings persistence and suspend/resume",
    "account": "Pair, relaunch, switch profiles, unlink and verify credentials removed",
    "library": "Plex, Jellyfin and Emby where supported. Search, Watchlist, watched, resume and server choice",
    "av": "Play sync.mp4, seek and pause repeatedly. Log first picture/audio delay and A/V offset",
    "tracks": "Switch audio and caption tracks, toggle subtitles, seek and check sync",
    "network": "Open a direct URL, interrupt networking, reconnect and replay",
    "stream": "Open channels.m3u, switch channels, play HLS and check audio",
    "read": "Open pages.cbz and text.txt, turn pages, close, reopen and verify position",
    "feeds": "Open feed.xml, play the enclosure, seek and resume",
    "multiview": "Add four feeds, change audio focus and layout, remove and re-add a tile",
    "main10": "Play pq.mp4, check 4K24 timing, black and white steps and expected HDR or SDR output",
    "p5": "Profile 5 conversion or safe refusal. Check for green/purple output",
    "p7mel": "Profile 7 MEL, confirm metadata path and compatible base fallback",
    "p7fel": "Profile 7 FEL, verify matched enhancement pictures and difference from base after seek",
    "p81": "Profile 8.1, confirm mapping or HDR10 base",
    "p84": "Profile 8.4, confirm HLG handling or safe fallback",
    "hdr10plus": "Confirm dynamic metadata on receiver or record fallback format",
    "display": "Record receiver mode before, during and after playback and on Back",
    "sustained": "Run representative 4K material for 30 min, record drops, timing, memory and thermal behavior",
}
FEATURES = {
    "gameLibrary": "Browse a game library, search for a title and verify launch from a connected PC",
    "independentLibraries": "Disconnect media servers. Browse a separate source, play a title and confirm back navigation",
    "watchTogether": "Host, join, reject mismatches, pause, seek, disconnect, rejoin and leave",
    "motionSynthesis": "Toggle smoothing on 24 fps SDR. Check output rate, dropped frames and fallback",
    "localIptvRecording": "Start and stop a TS capture, replay, interrupt network and handle full storage",
    "unattendedDvr": "Schedule on the server, leave the app, verify recording, then cancel another timer",
    "downloads": "Download, interrupt, resume, go offline, play and remove",
    "moonlight": "Launch a Moonlight session. Test picture, gamepad, audio, reconnect and exit",
    "steamRemotePlay": "Launch a Steam session. Test picture, gamepad, audio, reconnect and exit",
    "nativeDolbyVisionHdmi": "Verify actual DV playback with external HDMI capture and matching content",
}
TYPES = {".mkv": "video/x-matroska", ".mp4": "video/mp4", ".ts": "video/mp2t", ".m3u8": "application/vnd.apple.mpegurl",
         ".m3u": "audio/x-mpegurl", ".xml": "application/rss+xml", ".m4a": "audio/mp4", ".mp3": "audio/mpeg",
         ".txt": "text/plain", ".cbz": "application/vnd.comicbook+zip", ".srt": "text/plain", ".ass": "text/plain"}


def write_json(path, data):
    path.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


def digest(file):
    with file.open("rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()


def ffmpeg(directory, *args):
    subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-y", *args], cwd=directory, check=True)


HDR10_PARAMS = ("pools=2:frame-threads=2:log-level=error:repeat-headers=1:hdr10=1:colorprim=bt2020:"
                "transfer=smpte2084:colormatrix=bt2020nc:master-display="
                "G(13250,34500)B(7500,3000)R(34000,16000)WP(15635,16450)L(10000000,1):max-cll=1000,400")


def uhd_encoder(codec):
    if codec == "pq":
        # Convert the moving 709 test pattern to limited-range 10-bit PQ.
        return ["-vf", "zscale=pin=709:tin=709:min=709:rin=limited:p=2020:t=smpte2084:"
                "m=2020_ncl:r=limited:npl=203,format=yuv420p10le",
                "-c:v", "libx265", "-tag:v", "hvc1", "-x265-params",
                HDR10_PARAMS + ":scenecut=0:open-gop=0"]
    return (["-c:v", "libx264", "-x264-params", "threads=4:scenecut=0:colorprim=bt709:transfer=bt709:colormatrix=bt709"] if codec == "h264" else
                   ["-c:v", "libx265", "-tag:v", "hvc1", "-x265-params",
                    "pools=2:frame-threads=2:log-level=error:scenecut=0:open-gop=0:colorprim=bt709:transfer=bt709:colormatrix=bt709"])


def grid_media(folder, codec, seconds=1860):
    """Four independent closed GOPs. Repeat only video packets, keeping AAC continuous."""
    if codec not in ("h264", "hevc", "pq") or seconds < 4 or seconds % 4:
        raise ValueError("Invalid grid fixture request")
    pixel = "yuv420p10le" if codec == "pq" else "yuv420p"
    paths = {}
    for index, color in enumerate(("red", "yellow", "green", "blue"), start=1):
        base = folder / "gop.mp4"
        name = f"grid-{index}.mp4"
        # The number of white bars and the pulse pitch identify the source
        # even after a player changes the order or zooms in.
        marks = "".join(f",drawbox=x={120 + i*200}:y=80:w=120:h=360:t=fill:color=white" for i in range(index))
        pattern = ("testsrc2=size=3840x2160:rate=24:duration=4,"
                   f"drawbox=y=0:w=iw:h=520:t=fill:color={color}{marks},"
                   "drawbox=y=ih-160:w=iw:h=160:t=fill:color=white:enable='lt(mod(t,1),0.10)'")
        ffmpeg(folder, "-f", "lavfi", "-i", pattern, *uhd_encoder(codec), "-g", "96", "-bf", "0",
               "-pix_fmt", pixel, "-preset", "ultrafast", "-b:v", "3M", "-maxrate", "4M",
               "-bufsize", "4M", "-color_range", "tv", base.name)
        sound = (f"sine=frequency={220*index}:sample_rate=48000:duration={seconds},"
                 "volume='if(lt(mod(t,1),0.10),0.5,0)':eval=frame")
        ffmpeg(folder, "-stream_loop", str(seconds//4-1), "-i", base.name, "-f", "lavfi", "-i", sound,
               "-map", "0:v", "-map", "1:a", "-c:v", "copy", "-c:a", "aac", "-ac", "2",
               "-movflags", "+faststart", name)
        base.unlink()
        dest = (folder / name).resolve()
        video, audio = json.loads(subprocess.check_output(["ffprobe", "-v", "error", "-show_streams",
                                                           "-of", "json", str(dest)]))["streams"]
        if (video["codec_name"] != ("hevc" if codec == "pq" else codec)
                or video["pix_fmt"] != pixel
                or (codec == "pq" and (video["color_primaries"], video["color_space"], video["color_range"])
                    != ("bt2020", "bt2020nc", "tv"))
                or (video["width"], video["height"]) != (3840, 2160)
                or video["color_transfer"] != ("smpte2084" if codec == "pq" else "bt709") or int(video["nb_frames"]) != seconds*24
                or abs(float(video["duration"])-seconds) > .01 or audio["codec_name"] != "aac"
                or audio["channels"] != 2 or abs(float(audio["duration"])-seconds) > .05):
            raise ValueError("Grid video or audio failed verification")
        paths["/"+name] = dest
    return paths


def media(folder):
    folder.mkdir()
    # White flash and a short tone at each integer second.
    tone = ["-f", "lavfi", "-i", r"sine=frequency=880:sample_rate=48000:duration=12,volume='if(lt(mod(t,1),0.1),0.5,0)':eval=frame"]
    source = "testsrc2=size=1280x720:rate=24:duration=12,drawbox=color=white:t=fill:enable='lt(mod(t,1),0.1)'"
    ffmpeg(folder, "-f", "lavfi", "-i", source, *tone, "-c:v", "libx264", "-preset", "veryfast",
           "-x264-params", "colorprim=bt709:transfer=bt709:colormatrix=bt709", "-g", "48", "-sc_threshold", "0", "-pix_fmt", "yuv420p", "-color_primaries", "bt709",
           "-color_trc", "bt709", "-colorspace", "bt709", "-c:a", "aac", "-ac", "2",
           "-movflags", "+faststart", "sync.mp4")
    # One closed GOP. A lab can repeat the compressed packets for a half-hour
    # run without shipping a large file or stitching together player restarts.
    for codec in ("h264", "hevc"):
        encoder = uhd_encoder(codec)
        ffmpeg(folder, "-f", "lavfi", "-i", "testsrc2=size=3840x2160:rate=24:duration=4",
               *encoder, "-g", "96", "-bf", "0", "-pix_fmt", "yuv420p", "-preset", "ultrafast",
               "-b:v", "6M", "-maxrate", "8M", "-bufsize", "8M", "-color_primaries", "bt709",
               "-color_trc", "bt709", "-colorspace", "bt709", "-color_range", "tv",
               "-movflags", "+faststart", f"motion-{codec}.mp4")
    (folder / "sync.srt").write_text("1\n00:00:01,000 --> 00:00:03,000\nOne second\n\n"
                                    "2\n00:00:06,000 --> 00:00:08,000\nSix seconds\n", encoding="utf-8")
    (folder / "sync.ass").write_text(
        "[Script Info]\nScriptType: v4.00+\nPlayResX: 640\nPlayResY: 360\n"
        "[Events]\nFormat: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text\n"
        "Dialogue: 0,0:00:01.00,0:00:03.00,Default,,0,0,0,,{\\i1}One,\\Nsecond\n"
        "Dialogue: 0,0:00:06.00,0:00:08.00,Default,,0,0,0,,Six\\hseconds\n", encoding="utf-8")
    ffmpeg(folder, "-i", "sync.mp4", "-i", "sync.srt", "-i", "sync.ass",
           "-map", "0:v", "-map", "0:a", "-map", "0:a", "-map", "1:s", "-map", "2:s",
           "-c", "copy", "-c:a:1", "aac", "-filter:a:1", "volume=0",
           "-metadata:s:a:0", "title=Pulse", "-metadata:s:a:1", "title=Silent", "tracks.mkv")
    ffmpeg(folder, "-i", "sync.mp4", "-vn", "-c", "copy", "pulse.m4a")
    ffmpeg(folder, "-i", "sync.mp4", "-vn", "-c:a", "libmp3lame", "pulse.mp3")
    ffmpeg(folder, "-i", "sync.mp4", "-c", "copy", "-f", "mpegts", "channel.ts")
    ffmpeg(folder, "-i", "sync.mp4", "-c", "copy", "-hls_time", "2", "-hls_playlist_type", "vod", "sample.m3u8")
    # Neutral limited-range PQ patches at 0, 1, 10, 100, 203, 400 and 1000 nits.
    # Precompute a single planar image, then repeat it. No SDR-to-PQ relabeling.
    def pq(nits):
        t = (nits / 10000) ** (2610 / 16384)
        return round(64 + 876 * ((3424 / 4096 + 2413 / 128 * t) / (1 + 2392 / 128 * t)) ** (2523 / 32))
    row = b"".join(pq(n).to_bytes(2, "little") * 480 for n in [0, 1, 10, 100, 203, 400, 1000, 0])
    raw = folder / "frame.raw"
    raw.write_bytes(row * 2160 + b"\x00\x02" * (3840 * 1080))
    ffmpeg(folder, "-stream_loop", "-1", "-f", "rawvideo", "-pixel_format", "yuv420p10le",
           "-video_size", "3840x2160", "-framerate", "24", "-i", raw.name, *tone, "-t", "8",
           "-c:v", "libx265", "-preset", "ultrafast", "-x265-params", HDR10_PARAMS, "-g", "48",
           "-tag:v", "hvc1", "-c:a", "aac", "-movflags", "+faststart", "pq.mp4")
    raw.unlink()
    (folder / "channels.m3u").write_text("#EXTM3U\n" + "".join(
        f"#EXTINF:-1,Angle {n}\nchannel.ts?angle={n}\n" for n in range(1, 5))
        + "#EXTINF:-1,HLS\nsample.m3u8\n", encoding="utf-8")
    (folder / "feed.xml").write_text('<rss version="2.0"><channel><title>Fixture</title><item>'
        '<title>Pulse</title><enclosure url="pulse.m4a" type="audio/mp4" length="'
        + str((folder / "pulse.m4a").stat().st_size) + '"/></item></channel></rss>', encoding="utf-8")
    (folder / "text.txt").write_text("".join(f"Paragraph {i} — Pleazyng reader test.\n\n" for i in range(1, 301)),
                                     encoding="utf-8")
    with zipfile.ZipFile(folder / "pages.cbz", "w") as book:
        for i, color in enumerate(["red", "green", "blue"], 1):
            ffmpeg(folder, "-f", "lavfi", "-i", f"color={color}:size=480x640", "-frames:v", "1",
                   "-threads", "1", "page.png")
            book.write(folder / "page.png", f"{i:02}.png")
    (folder / "page.png").unlink()
    for name, expected in [("sync.mp4", ("h264", 1280, 720, "bt709", "yuv420p", 288)),
                           ("motion-h264.mp4", ("h264", 3840, 2160, "bt709", "yuv420p", 96)),
                           ("motion-hevc.mp4", ("hevc", 3840, 2160, "bt709", "yuv420p", 96)),
                           ("pq.mp4", ("hevc", 3840, 2160, "smpte2084", "yuv420p10le", 192))]:
        v = json.loads(subprocess.check_output(["ffprobe", "-v", "error", "-show_streams",
                        "-select_streams", "v:0", "-of", "json", str(folder / name)]))["streams"][0]
        actual = v["codec_name"], v["width"], v["height"], v["color_transfer"], v["pix_fmt"], int(v["nb_frames"])
        if actual != expected:
            raise ValueError((name, expected, actual))
    for name in ["sync.mp4", "tracks.mkv", "channel.ts", "sample.m3u8", "pulse.m4a", "pulse.mp3", "pq.mp4", "motion-h264.mp4", "motion-hevc.mp4"]:
        ffmpeg(folder, "-xerror", "-i", name, "-enc_time_base:v", "1:90000", "-f", "null", "-")


ENCODER_CLIENTS = {"browser", "vega", "roku", "harmonyos", "xboxSeriesS", "xboxSeriesX", "switch2", "ps5"}


def encoder_form(platform):
    fields = ["directReleases", "failedReleases", "wrongTargetReleases", "jobsBefore", "jobsAfter",
              "otherBeforeMs", "otherAfterMs"]
    if platform in ENCODER_CLIENTS:
        fields.extend(["normalReleases", "replacementBeforeMs", "replacementAfterMs"])
    if platform == "ps5":
        fields.append("reopenReleases")
    if platform == "switch2":
        fields.append("audioReleases")
    return dict.fromkeys(fields)


def check_encoders(platform, data):
    # Accept only the expected numeric measurements. Never echo submitted
    # field names, identifiers or values in an error or in a review.
    if not isinstance(data, dict) or data.keys() != encoder_form(platform).keys():
        raise ValueError("Use the unmodified platform encoder form")
    if any(type(value) is not int or not 0 <= value <= 2**53 - 1 for value in data.values()):
        raise ValueError("Complete every encoder field with a nonnegative integer")
    issues = []
    for field, count in (("directReleases", 0), ("failedReleases", 1), ("wrongTargetReleases", 0),
                         ("normalReleases", 1), ("reopenReleases", 0), ("audioReleases", 1)):
        if field in data and data[field] != count:
            issues.append(f"{field} should be {count}")
    before = 3 if platform in ENCODER_CLIENTS else 2
    if data["jobsBefore"] != before or data["jobsAfter"] != before - 1:
        issues.append("Expected exactly the test jobs and only the abandoned job to end")
    for stream in ("other", "replacement"):
        if stream + "BeforeMs" in data and data[stream + "AfterMs"] <= data[stream + "BeforeMs"]:
            issues.append(f"The {stream} stream did not advance")
    return issues


def reports(catalog):
    for platform in dict.fromkeys([*catalog["platforms"], "freebsd"]):
        cases = dict(CASES)
        for key, feature in catalog["features"].items():
            if platform in feature["platforms"]:
                cases[key] = FEATURES.get(key, feature["label"])
        if platform in ("ps5", "switch2", "xboxSeriesS", "xboxSeriesX"):
            cases["gameLibrary"] = ("Save Moonlight apps and a Steam ID. Search, favorite, relaunch, play, check recent games, "
                                    "rename the Sunshine app and check that the old shortcut cannot launch it silently. Remove both.")
        if platform in ("browser", "vega", "roku"):
            cases["gameLibrary"] = ("Save two gateway invitations with the same game name on different services. Search, "
                                    "favorite and relaunch both. After restarting, verify the names remain, each needs "
                                    "a fresh invitation and saved data contains no links or keys. Remove both games.")
        if platform in ("ps5", "switch2", "xboxSeriesS", "xboxSeriesX", "harmonyos", "vega", "browser", "roku"):
            cases["atomFeed"] = ("Open the public HTTPS /atom.xml. Verify one episode named Atom pulse, MP3 audio "
                                 "and no playback of the alternate video link.")
        if platform == "switch2":
            cases["main10"] += (". Disable Native HDR output, enable HDR to SDR and run counters with "
                                "--expect hevcSoftware baseTenBit toneMapped. Repeat with Native HDR output on "
                                "and --expect hevcSoftware baseTenBit nativeHdr. Verify HDMI independently.")
            cases["hevc4k"] = ("Disable neural motion. Run the UHD HEVC Main feed for 31 minutes and check "
                               "single --expect hevc --require hevcHardware. Repeat with the Main10 PQ feed "
                               "and --require hevcSoftware baseTenBit nativeHdr. Verify HDMI separately.")
            cases["p7fel"] += " Run counters with --expect fel tenBit. Check SDR gradients through a seek."
            cases["feeds"] = ("In Audio and podcasts use X to open HTTPS /feed.xml and /podcast.xml separately. "
                              "Download both episodes. Stop, restart offline and play from the saved position. "
                              "Cancel a third transfer and check for partial files.")
        if platform == "ps5":
            cases["grid4k"] = ("Open /grid-1.mp4 through /grid-4.mp4 for 31 minutes. Save Playback diagnostics "
                               "and review the four pane submissions and gaps with the ps5 command.")
            cases["fel4k"] = "Use an isolated Profile 7 FEL session. Export Playback diagnostics and compare against the base."
            cases["neural4k"] = "Test Neural Pixel and 4K ANVIL separately. Export Playback diagnostics and record the inference size and missed budgets."
            cases["localIptvRecording"] = ("Open Live TV, record /live.ts over HTTPS, stop early and replay from Downloads. "
                                           "Discard a second recording and confirm no partial file remains.")
        if platform in ("ps5", "switch2", "xboxSeriesS", "xboxSeriesX"):
            cases["localIptvRecording"] += (" Schedule /sample.m3u8 one minute ahead. Cancel and check no request or file. "
                                             "Repeat, wait for the timer and verify one 12-second clip with audio.")
        if platform in ("roku", "vega", "harmonyos", "browser"):
            cases["unattendedDvr"] = ("Use a Jellyfin or Emby tuner. Back out of one confirmation and check no timer exists. "
                                      "Schedule another, close the app, check the recording and cancel a future timer.")
            cases["independentLibraries"] = ("Save /public.m3u and /podcast.xml over HTTPS. Favorite and search, restart, "
                                             "play a video and podcast with no media account, then remove both sources.")
        if platform == "roku":
            cases["read"] = ("Open HTTPS /text.txt. Change pages, scroll, press Back and reopen. "
                             "Check page memory after a restart and reject files above 2 MiB.")
            cases["captions"] = ("Add HTTPS /sync.srt, then open public HTTPS /sync.mp4. Choose external subtitles "
                                 "with the star key. Check timing and verify the track is absent from the next video.")
            cases["localIptvRecording"] = ("Save /sample.m3u8 over HTTPS. Record the HLS clip and verify offline replay. "
                                           "On a live media playlist stop after two segments, then discard a second attempt. "
                                           "Set a timer one minute ahead. Cancel with Back, then retry and verify the start.")
            cases["downloads"] = ("Cache /pulse.mp3 and /sync.mp4 from saved HTTPS sources. Remove the sources, disconnect "
                                  "and play each cached copy. Verify deletion, cancellation and graceful cache eviction.")
            cases["watchTogether"] = ("On Roku OS 16+ select Watch Together, host or join, then play /sync.mp4. "
                                      "Verify pause, seek, title mismatch, network loss, manual rejoin and Back to leave. "
                                      "Check ordinary playback still works on older firmware.")
        if platform == "harmonyos":
            cases["captions"] = ("While playing sync.mp4, pick sync.srt and sync.ass separately. Test delay, "
                                 "backward seek, overlapping lines, removal and changing the video.")
            cases["localIptvRecording"] = ("Save /live.ts over HTTPS as Video. Record, stop and save, then reopen offline. "
                                           "Verify playback and deletion. Discard another recording and check for partial files. "
                                           "Schedule /sample.m3u8 one minute ahead. Cancel before start, retry, and play "
                                           "all six segments offline. Leave the page during another timer and verify cancellation.")
            cases["watchTogether"] = ("Try sync.mp4 and the same shared title on two devices. Check play, pause, seek, "
                                      "rejection of a different copy, loss of connection, manual rejoin and leave.")
            cases["downloads"] = ("Save /pulse.mp3 as Audio and download it. Remove its source, go offline and restart. "
                                  "Play and delete the copy. Cancel another transfer and check for partial copies.")
        if platform in ("browser", "vega"):
            cases["feedAutomation"] = ("Save /podcast.xml. Check no download occurs until opt-in. Enable automatic saving, "
                                       "reload and check for exactly one episode. Disable and verify the copy remains.")
            if platform == "browser":
                cases["podcastBackground"] = ("On a browser with periodic sync permission, follow /podcast.xml and close the "
                                               "player. Publish a new episode on the next UTC day. Check offline after the "
                                               "scheduled pass. Revoke and repeat. Record unsupported if the API is absent.")
            cases["read"] = ("Open HTTPS /pages.cbz and /text.txt. Turn a page, close and reopen to verify resume. "
                             "Check comic colors. Save a named copy, restart offline, read and remove it. Reject an oversized download.")
            cases["captions"] = ("Play /sync.mp4 and load HTTPS /sync.srt and /sync.ass separately. Seek, apply a two-second delay, "
                                 "remove captions and check that cues do not leak into the next video.")
            cases["localIptvRecording"] = ("Save /live.ts as Audio or video. Record, stop and play the clip offline. "
                                           "Discard the second attempt and verify that no copy appears. "
                                           "Schedule /sample.m3u8 one minute ahead. Cancel before start, then retry. "
                                           "Verify all six TS segments play once in the 12-second offline MP4.")
            cases["watchTogether"] = ("Host with a shared title on sync.mp4. Join from another client. Verify guest playback, "
                                      "pause, seek, title mismatch, disconnect and manual rejoin.")
            cases["downloads"] = ("Save /pulse.mp3 as an audio file and download it. Remove the URL, go offline, "
                                  "restart, play the copy and delete it. Repeat with a filtered /podcast.xml episode, test resume and cancellation.")
        if platform in ("switch2", "xboxSeriesS", "xboxSeriesX"):
            cases.update(
                directMoonlight="No gateway. Pair by PIN, select an app, verify stereo audio and pad, cancel, reconnect.",
                directSteam="No gateway. Discover the entered PC on the LAN, pair by PIN, launch Big Picture and reconnect.",
                fel4k="Play a confirmed nested FEL source at 3840x2160 for 30 continuous minutes. Save both reports.",
                neural4k="Enable neural processing on 4K24 BT.709 SDR motion. Check midpoint coverage for 30 minutes.",
                grid4k="Run four independent UHD sources for 30 minutes. Verify each output visually, "
                       "switch audio, then save per-pane counts and timing. Test a failed pane separately.")
        if platform in ("xboxSeriesS", "xboxSeriesX"):
            cases["tracks"] += ". Play tracks.mkv with neural motion enabled. Choose the ASS track and verify two lines at 1 s."
            cases["sdrMapping"] = ("On an SDR display, play a direct nested P7 FEL file. Check color, seek and run counters "
                                   "with --expect toneMapped fel. Test Profile 5, 8.1 and untagged PQ separately.")
            cases["dvPlayback"] = "Play a supported P5 or P8.1. Check selected track and independent HDMI capture, then test fallback."
            cases["modeTest"] = "Test each advertised HDMI mode, then check timed restore and Back"
        if platform in ("switch2", "xboxSeriesS", "xboxSeriesX", "ps5", "browser", "vega", "harmonyos", "roku"):
            cases["localIptvRecording"] += (" Record /window.m3u8 and verify all 12 seconds without repeats. "
                                             "Reject /gap.m3u8. Stop during /stall.m3u8 and verify a four-second clip.")
        if platform == "switch2":
            cases["library"] += (
                ". Check PlaySessionId across pause, seek and rapid title changes with mixed-case HLS keys. "
                "Use a session containing reserved characters. Verify the same decoded value in the "
                "report and encoder release. Record only whether they match.")
        else:
            cases["library"] += (
                ". Play a Jellyfin title with two versions. Pause, seek, resume and stop. Check server "
                "reports against the playing version and position. Compare MediaSourceId and PlaySessionId "
                "where supplied. Record matches only, without tokens, identifiers or URLs.")
            if platform in ("browser", "vega", "roku", "harmonyos"):
                cases["library"] += (
                    " Force a supported retry and switch titles. Verify one stop per started attempt, "
                    "no progress on the previous title and no reports sent to another account.")
            elif platform in ("xboxSeriesS", "xboxSeriesX"):
                cases["library"] += (
                    " Open two titles in quick succession. Delay the first response and verify the "
                    "second title keeps its own session through conversion.")
            elif platform == "ps5":
                cases["library"] += (
                    " Use a test server with a session containing +, / and &. Verify conversion "
                    "receives one intact session value and the report contains the same value.")
            else:
                cases["library"] += (
                    " Have a test server return mixed-case HLS query keys. Verify converted playback "
                    "and probe cleanup use the server's session and source.")
        if platform in ENCODER_CLIENTS:
            cases["encoderRelease"] = (
                "Use a controlled Plex, Jellyfin or Emby server. Start two independent conversions. "
                "Delay cleanup of the first while opening its replacement. Verify only the first job "
                "ends and both remaining streams advance. Reject a manifest before the first frame "
                "and check for one scoped release. Direct play must issue no encoder release. "
                "Record job counts and timing only.")
            if platform in ("xboxSeriesS", "xboxSeriesX"):
                cases["encoderRelease"] += (
                    " Close and reopen a saved multiview layout. Verify fresh sessions per converted pane "
                    "and no disruption to adjacent panes when one ends.")
            elif platform == "ps5":
                cases["encoderRelease"] += (
                    " Set a foreground bitrate limit and switch audio during conversion. Verify no release "
                    "on an internal reopen, then one release when leaving the title.")
            elif platform == "switch2":
                cases["encoderRelease"] += (
                    " Change the converted audio track while video continues. Verify the audio job ends "
                    "independently. Cancel a failed open and check the previous timeline stays intact.")
        else:
            cases["encoderRelease"] = (
                "Reject a Jellyfin or Emby Dolby Vision compatibility manifest after conversion starts. "
                "Fail the stop report and verify the rejected probe still releases its own encoder. "
                "Check a concurrent job survives and accepted manifests continue playing. Record counts only.")
        cases["encoderRelease"] += " Run the kit's encoders check on redacted observations."
        yield platform, {"model": "", "firmware": "", "build": "", "distribution": "", "display": "",
                         "platform": platform, "catalog": catalog["revision"],
                         "cases": {k: {"test": v, "status": "untested", "evidence": ""} for k, v in cases.items()}}


def edition_reports(catalog, templates):
    # The same platform can have different features in store and direct builds.
    # Keep the cross-platform smoke checks and replace only the catalog cases.
    for platform, channels in catalog["editions"].items():
        for channel in channels:
            template = templates[platform]
            cases = dict(template["cases"])
            coverage = {}
            for key, feature in catalog["features"].items():
                state = "unavailable"
                if platform in feature["platforms"]:
                    overrides = feature.get("platformOverrides", {}).get(platform, {})
                    state = overrides.get("availability", feature["availability"])
                    if channel in feature.get("restrictedChannels", []):
                        state = "restricted"
                coverage[key] = state
                if state in ("restricted", "unavailable"):
                    cases.pop(key, None)
            yield f"{platform}-{channel}", dict(template, distribution=channel, cases=cases, coverage=coverage)


def validate(template, report):
    for key in ["model", "firmware", "build", "distribution", "display"]:
        if not isinstance(report.get(key), str) or not report[key].strip():
            raise ValueError(f"Missing device field {key}")
    if template["distribution"] and (template["distribution"] != report["distribution"] or
                                     template.get("coverage") != report.get("coverage")):
        raise ValueError("Wrong edition or modified feature coverage")
    if any(report[k] != template[k] for k in ["platform", "catalog"]) or report["cases"].keys() != template["cases"].keys():
        raise ValueError("Wrong platform, catalog or case set")
    blockers = []
    for key, case in report["cases"].items():
        if case["test"] != template["cases"][key]["test"] or case["status"] not in (
                "pass", "failed", "blocked", "unsupported", "untested"):
            raise ValueError(f"Invalid case {key}")
        if case["status"] == "untested" or not isinstance(case["evidence"], str) or not case["evidence"].strip():
            raise ValueError(f"Missing result or evidence for {key}")
        if case["status"] != "pass":
            blockers.append(key + "=" + case["status"])
    return blockers


def extend_motion(source, directory):
    destination = directory / "soak.mp4"
    ffmpeg(directory, "-stream_loop", "464", "-i", str(source), "-map", "0:v:0", "-c", "copy",
           "-movflags", "+faststart", destination.name)
    info = json.loads(subprocess.check_output(["ffprobe", "-v", "error", "-select_streams", "v:0",
                      "-show_streams", "-of", "json", str(destination)]))["streams"][0]
    if int(info["nb_frames"]) != 44640 or abs(float(info["duration"])-1860) > 0.01:
        raise ValueError("Unexpected duration of the repeated UHD fixture")
    return destination.resolve()


def public_lists(origin, paths):
    if not origin:
        return {}
    if not re.fullmatch(r"https://[A-Za-z0-9.-]+(?::[0-9]{1,5})?", origin) or urlsplit(origin).port == 0:
        raise ValueError("Expected an HTTPS origin with no path, query or credentials")
    length = paths["/pulse.mp3"].stat().st_size
    return {
        "/public.m3u": ("audio/x-mpegurl", (
            f"#EXTM3U\n#EXTINF:-1,Sync\n{origin}/sync.mp4\n#EXTINF:-1,Pulse\n{origin}/pulse.mp3\n"
            f"#EXTINF:-1,HLS\n{origin}/sample.m3u8\n").encode()),
        "/atom.xml": ("application/atom+xml", (
            '<feed xmlns="http://www.w3.org/2005/Atom"><title>Fixture</title><id>urn:pleazyng:fixture</id>'
            '<updated>2026-12-30T00:00:00Z</updated><author><name>Pleazyng</name></author>'
            '<entry><title>Atom pulse</title><id>urn:pleazyng:pulse</id><updated>2026-12-30T00:00:00Z</updated>'
            '<summary>Audio fixture</summary>'
            f'<link rel="alternate" href="{origin}/sync.mp4"/>'
            f'<link rel="enclosure" href="{origin}/pulse.mp3" type="audio/mpeg" length="{length}"/>'
            '</entry></feed>').encode()),
        "/podcast.xml": ("application/rss+xml", (
            '<rss version="2.0"><channel><title>Fixture</title><item><title>Pulse</title>'
            f'<enclosure url="{origin}/pulse.mp3" type="audio/mpeg" length="{length}"/>'
            '</item></channel></rss>').encode()),
    }


class RecordingFixtures:
    """Use the six verified VOD segments to exercise live and interrupted capture."""

    def __init__(self):
        self.started = {}
        self.lock = threading.Lock()

    def playlist(self, path, body, now):
        # A bounded set of independent slots avoids tracking addresses or
        # merging tests from different devices behind one reverse proxy.
        match = re.fullmatch(r"/(window|gap|stall)(?:-[1-8])?[.]m3u8", path)
        if not match:
            return None
        mode = match[1]
        first = 0
        ended = mode == "stall"
        if not ended:
            with self.lock:
                start = self.started.get(path)
                if start is None or now - start >= 15:
                    start = now
                    if body:
                        self.started[path] = start
                age = max(0, int((now - start) // 2))
            if mode == "gap":
                first = 4 if age else 0
                ended = age > 0
            else:
                first = min(3, age)
                ended = first == 3
        lines = ["#EXTM3U", "#EXT-X-VERSION:3", "#EXT-X-TARGETDURATION:2", f"#EXT-X-MEDIA-SEQUENCE:{first}"]
        for index in range(first, min(first + 3, 6)):
            lines.extend(["#EXTINF:2.000,", "delayed.ts" if mode == "stall" and index == 2 else f"sample{index}.ts"])
        if ended:
            lines.append("#EXT-X-ENDLIST")
        return ("\n".join(lines) + "\n").encode()


def serve_files(root, manifest, host, port, long_fixture=None, origin=None, tls=None, grid_fixture=None):
    root = root.resolve()
    paths = {}
    for name, sha in manifest["media"].items():
        file = root / "media" / name
        if (not re.fullmatch(r"[a-zA-Z0-9_.-]+", name) or file.suffix not in TYPES or
                file.resolve() != root.resolve() / "media" / name or not file.is_file() or digest(file) != sha):
            raise ValueError(f"Invalid fixture {name}")
        paths["/" + name] = file

    if long_fixture is not None:
        codec, directory = long_fixture
        paths["/soak.mp4"] = extend_motion(paths[f"/motion-{codec}.mp4"], directory)

    if grid_fixture:
        paths.update(grid_media(grid_fixture[1], grid_fixture[0]))
    playlists = public_lists(origin, paths)
    slots = threading.BoundedSemaphore(2)
    recordings = RecordingFixtures() if playlists and all(f"/sample{i}.ts" in paths for i in range(6)) else None

    class Handler(http.server.BaseHTTPRequestHandler):
        def do_HEAD(self):
            self.send_file(False)

        def do_GET(self):
            self.send_file(True)

        def send_file(self, body):
            path = urlsplit(self.path).path
            dynamic = recordings.playlist(path, body, time.monotonic()) if recordings else None
            if dynamic is not None or path in playlists:
                kind, data = (TYPES[".m3u8"], dynamic) if dynamic is not None else playlists[path]
                self.send_response(200)
                self.send_header("Content-Type", kind)
                self.send_header("Cache-Control", "no-store")
                self.send_header("Access-Control-Allow-Origin", "*")
                self.send_header("Content-Length", str(len(data)))
                self.end_headers()
                if body:
                    self.wfile.write(data)
                return
            if path == "/delayed.ts" and recordings:
                # HEAD must return the full length for Roku. Pause after a
                # partial packet so a manual stop cannot salvage this segment.
                if not slots.acquire(blocking=False):
                    return self.send_error(503)
                try:
                    segment = paths["/sample2.ts"]
                    if segment.resolve() != segment or not segment.is_file():
                        return self.send_error(404)
                    self.send_response(200)
                    self.send_header("Content-Type", TYPES[".ts"])
                    self.send_header("Content-Length", str(segment.stat().st_size))
                    self.send_header("Access-Control-Allow-Origin", "*")
                    self.send_header("Cache-Control", "no-store")
                    self.end_headers()
                    if body:
                        self.connection.settimeout(10)
                        with segment.open("rb") as stream:
                            self.wfile.write(stream.read(4096))
                            time.sleep(6)
                            shutil.copyfileobj(stream, self.wfile)
                except (ConnectionError, OSError):
                    pass
                finally:
                    slots.release()
                return
            if path == "/live.ts" and playlists:
                if not slots.acquire(blocking=False):
                    return self.send_error(503)
                try:
                    self.send_response(200)
                    self.send_header("Content-Type", "video/mp2t")
                    self.send_header("Access-Control-Allow-Origin", "*")
                    self.send_header("Connection", "close")
                    self.end_headers()
                    if not body:
                        return
                    self.connection.settimeout(10)
                    # Remux at source cadence with continuous timestamps so Stop
                    # and Discard can be exercised before the stream ends.
                    with subprocess.Popen(["ffmpeg", "-v", "error", "-nostdin", "-re", "-stream_loop", "-1",
                                           "-i", str(paths["/sync.mp4"]), "-c", "copy", "-f", "mpegts", "pipe:1"],
                                          stdout=subprocess.PIPE) as process:
                        try:
                            while block := process.stdout.read(188 * 64):
                                self.wfile.write(block)
                        except (ConnectionError, OSError):
                            pass
                        finally:
                            process.kill()
                finally:
                    slots.release()
                return
            file = paths.get(path)
            if not file or file.resolve() != file or not file.is_file():
                return self.send_error(404)
            size = file.stat().st_size
            start, end = 0, size - 1
            request = self.headers.get("Range")
            if request is not None:
                match = re.fullmatch(r"bytes=(\d{0,18})-(\d{0,18})", request)
                if not match or not any(match.groups()):
                    return self.send_error(416)
                first, last = match.groups()
                if not first:
                    start = max(0, size - int(last))
                else:
                    start = int(first)
                    if last:
                        end = min(end, int(last))
                if start > end:
                    self.send_response(416)
                    self.send_header("Content-Range", f"bytes */{size}")
                    self.end_headers()
                    return
            self.send_response(206 if request else 200)
            self.send_header("Accept-Ranges", "bytes")
            self.send_header("Access-Control-Allow-Origin", "*")
            self.send_header("Content-Type", TYPES[file.suffix])
            self.send_header("Content-Length", str(end - start + 1))
            if request:
                self.send_header("Content-Range", f"bytes {start}-{end}/{size}")
            self.end_headers()
            if body:
                with file.open("rb") as stream:
                    stream.seek(start)
                    remaining = end - start + 1
                    while remaining:
                        chunk = stream.read(min(remaining, 65536))
                        if not chunk:
                            break
                        self.wfile.write(chunk)
                        remaining -= len(chunk)

    server = http.server.ThreadingHTTPServer((host, port), Handler)
    if tls:
        server.socket = tls.wrap_socket(server.socket, server_side=True)
    return server


def session_fields(data):
    # Legacy standalone reports are useful for diagnosis. A combined
    # qualification requires a run identifier from both writers.
    if "session" not in data:
        return set()
    if type(data["session"]) is not int or not 0 < data["session"] < 2**53:
        raise ValueError("Invalid playback session")
    return {"session"}


def check_pair(data, timing, fps):
    if not session_fields(data) or not session_fields(timing):
        return ["missing playback session identifier"]
    if data["session"] != timing["session"]:
        return ["reports from different playback sessions"]
    # Two pictures of scheduling jitter over the shortest sample (5 s).
    if not timing.get("minMilliFps") or not timing.get("maxMilliFps"):
        return ["missing per-interval frame rates"]
    if max(abs(timing[key] - fps*1000) for key in ("minMilliFps", "maxMilliFps")) > 401:
        return ["source cadence varied outside the sampling tolerance"]
    return []


def counters(data, expect, *, pane=False):
    device = data["platform"]
    common = {"schema", "error", "fel", "rpuOnly", "midpoints"}
    if device == "switch2":
        fields = common | {"decoded", "shown", "dropped", "midpointMisses", "seeks",
                           "rebuffers", "serverConverted", "elapsedMs"}
        fields.update(k for k in ("tenBit", "baseTenBit") if k in data)
        route = {"hevcHardware", "hevcSoftware", "toneMapped"}
        if not pane:
            route.update(("displayQueried", "hdrFormats"))
        hdr = {"nativeHdr", "hdrFallbacks", "hdrSwaps", "hdrSwapFailures", "unmappedTenBit"}
        if hdr.intersection(data):
            fields.update(hdr | route | {"baseTenBit"})
        if route.intersection(data):
            fields.update(route)
    elif device == "xbox":
        fields = common | {"width", "height", "profile", "sourceFrames", "overBudget",
                           "peakUs", "gpu", "d3d11va"}
        if "toneMapped" in data:
            fields.add("toneMapped")
    else:
        raise ValueError("Unknown playback counter source")
    if set(data) != fields | {"platform"} | session_fields(data) or data["schema"] != 1 or any(
            type(data[k]) is not int or not 0 <= data[k] < 2**63 for k in fields):
        raise ValueError("Invalid counter schema or unexpected fields")
    frames = data["shown"] if device == "switch2" else data["sourceFrames"]
    issues = [k for k in ("error", "overBudget", "dropped", "midpointMisses",
                          "rebuffers", "serverConverted") if data.get(k)]
    if not frames:
        issues.append("no source frames")
    if data["fel"] + data["rpuOnly"] > frames or data["midpoints"] > frames:
        raise ValueError("Inconsistent picture counts")
    if data.get("toneMapped", 0) > frames:
        raise ValueError("Inconsistent SDR tone mapping count")
    if device == "switch2" and "hevcHardware" in data:
        if not pane and (data["displayQueried"] > 1 or data["hdrFormats"] > 3 or (
                not data["displayQueried"] and data["hdrFormats"])):
            raise ValueError("Invalid Switch 2 display capabilities")
        if data["hevcHardware"] + data["hevcSoftware"] > frames:
            raise ValueError("Inconsistent HEVC picture counts")
        native = data.get("nativeHdr", 0)
        unmapped = data.get("unmappedTenBit", 0)
        routed = data["toneMapped"] + native + unmapped
        if routed > frames or not unmapped <= data.get("baseTenBit", 0) <= routed:
            raise ValueError("Inconsistent Switch 2 HDR routes")
        # The HEVC hardware trial is NV12 SDR only. A frame cannot
        # simultaneously count as a Main10 or HDR software picture.
        if data["hevcHardware"] + max(routed, data.get("tenBit", 0) + data.get("baseTenBit", 0),
                                      data["fel"] + data["rpuOnly"]) > frames:
            raise ValueError("Incompatible Switch 2 hardware HEVC and HDR counts")
        fallback = data.get("hdrFallbacks", 0)
        if fallback > frames - native or (fallback and not native):
            raise ValueError("Invalid HDR fallback count")
        if data.get("hdrSwapFailures"):
            issues.append("HDR swap failed")
        if native and "nativeHdr" in expect:
            # A source frame triggers acquisition on the following render.
            # Repeated swaps (e.g. paused playback) cannot replace source frames.
            if fallback or frames - native > 2:
                issues.append("native HDR interrupted or late")
            if native < 30 or data["hdrSwaps"] < native:
                issues.append("insufficient HDR frames or swaps")
    if data.get("baseTenBit", 0) > frames - data["fel"] - data["rpuOnly"]:
        raise ValueError("Inconsistent Main10 base picture count")
    if data.get("tenBit", 0) > data["fel"] + data["rpuOnly"]:
        raise ValueError("Inconsistent 10-bit picture count")
    if device == "switch2" and frames + data["dropped"] > data["decoded"]:
        raise ValueError("Inconsistent decoded frame count")
    for key in expect:
        if key not in fields or not data[key]:
            issues.append(f"{key} absent")
        elif key in ("fel", "rpuOnly", "tenBit", "baseTenBit", "hevcHardware", "hevcSoftware", "toneMapped", "gpu", "d3d11va") and data[key] < frames:
            issues.append(f"{key} covered only {data[key]} of {frames} source frames")
    return issues


def edition_matrix(editions, reports):
    results = {key: {"status": "untested", "coverage": template["coverage"]} for key, template in editions.items()}
    for report in reports:
        key = f'{report["platform"]}-{report["distribution"]}'
        if key not in editions or results[key]["status"] != "untested":
            raise ValueError(f"Unknown or duplicate edition {key}")
        blockers = validate(editions[key], report)
        results[key].update(status="review" if blockers else "recorded", build=report["build"], issues=blockers)
    return results


RUNS = {"hevc": "hevc4kMs", "fel": "fel4kMs", "neural": "neural4kMs", "grid": "grid4kMs",
        "grid-clock": "gridClock4kMs", "dv-clock": "dvClock4kMs"}


def soak(data, route):
    device = data["platform"]
    fields = {"schema", "error", "intervals", "breaks", "observedMs", *RUNS.values()}
    windows = {"sampledPictures", "pictureStalls"}
    if not (windows | {"hevc4kMs"}).intersection(data):
        # Read old reports for diagnostics. Combined checks need gap evidence.
        fields.remove("hevc4kMs")
        windows = set()
    else:
        for key in windows:
            counts = data.get(key)
            if not isinstance(counts, list) or len(counts) != 4 or any(
                    type(n) is not int or not 0 <= n < 2**32 for n in counts):
                raise ValueError("Invalid per-pane timing counters")
        if any(stalls > pictures for stalls, pictures in zip(data["pictureStalls"], data["sampledPictures"])):
            raise ValueError("More stalls than measured pictures")
    if "minMilliFps" in data or "maxMilliFps" in data:
        fields.update(("minMilliFps", "maxMilliFps"))
    if device not in ("switch2", "xbox") or set(data) != fields | windows | {"platform"} | session_fields(data) or data["schema"] != 1 or any(
            type(data[k]) is not int or not 0 <= data[k] < 2**63 for k in fields):
        raise ValueError("Invalid timed report")
    low, high = data.get("minMilliFps", 0), data.get("maxMilliFps", 0)
    if (low or high) and not 19000 <= low <= high <= 61000:
        raise ValueError("Invalid sampled cadence")
    elapsed = data["observedMs"]
    if not 5000 * data["intervals"] <= elapsed <= 6500 * data["intervals"] or sum(
            data.get(field, 0) for field in RUNS.values()) > elapsed or data["error"] > 1:
        raise ValueError("Inconsistent sample duration or result")
    absent = ("hevc",) if device == "xbox" else ("grid-clock", "dv-clock")
    if route in absent or any(data.get(RUNS[field], 0) for field in absent):
        raise ValueError("Unsupported measurement for this device")
    issues = []
    if data["error"]:
        issues.append("playback ended with an error")
    if data.get(RUNS[route], 0) < 1800000:
        issues.append("no continuous 30-minute UHD interval on this path")
    return issues


PROCESSING_REQUIREMENTS = ("fel", "gpu", "d3d11va", "hevcHardware", "hevcSoftware",
                     "nativeHdr", "baseTenBit", "tenBit", "toneMapped")


def check_picture_window(timing, fps, index, total):
    """Check only the pictures inside the common measurement window."""
    if "sampledPictures" not in timing:
        return ["missing source picture gap measurements"]
    count = timing["sampledPictures"][index]
    issues = []
    if timing["pictureStalls"][index]:
        issues.append("source picture gap over 250 ms or clock reversal")
    if count > total or abs(count - timing["observedMs"] * fps / 1000) > 2:
        issues.append("picture count outside measured cadence")
    return issues


def check_single(data, timing, route, fps=24, require=()):
    """Require both a continuous measured interval and full-session picture evidence."""
    if route not in ("fel", "neural", "hevc") or type(fps) not in (int, float) or not 19 <= fps <= 61:
        raise ValueError("Invalid single-player test or frame rate")
    if data["platform"] != timing["platform"]:
        raise ValueError("Different counter and timing platforms")
    device = data["platform"]
    issues = soak(timing, route) + check_pair(data, timing, fps)
    if route == "hevc" and len({"hevcHardware", "hevcSoftware"}.intersection(require)) != 1:
        raise ValueError("Select exactly one HEVC decoder with --require hevcHardware or hevcSoftware")
    features = [] if route == "hevc" else ["fel" if route == "fel" else "midpoints"]
    for key in require:
        if key not in PROCESSING_REQUIREMENTS:
            raise ValueError("Unknown processing requirement")
        if key not in features:
            features.append(key)
    issues.extend(counters(data, features))
    duration = timing.get(RUNS[route], 0)
    if timing["breaks"] or timing["observedMs"] != duration:
        issues.append("timing interrupted during this session")
    if any(timing.get(field, 0) for name, field in RUNS.items() if name != route):
        issues.append("other playback paths present")
    frames = data["shown"] if device == "switch2" else data["sourceFrames"]
    issues.extend(check_picture_window(timing, fps, 0, frames))
    if any(timing.get("sampledPictures", [])[1:]):
        issues.append("other panes present during single playback")
    if device == "switch2":
        if data["elapsedMs"] < timing["observedMs"] or data["seeks"]:
            issues.append("invalid duration or seek during continuous playback")
    else:
        if (data["width"], data["height"]) != (3840, 2160):
            issues.append("decoder did not report UHD")
        if "fel" in features and data["profile"] != 7:
            issues.append("wrong Dolby Vision profile")
        if not data["peakUs"] or data["peakUs"] > 1000000 / fps + 1:
            issues.append("missing or over-budget decoder timing")
    # Counters include startup and the final fragment after the last sample.
    # A five-second sample can be as long as 6.5s at either boundary.
    if frames + 2 < fps * duration / 1000:
        issues.append("too few frames for the declared cadence")
    if frames - 2 > fps * (timing["observedMs"] + 13000) / 1000:
        issues.append("too many frames for the measured interval")
    if route == "neural" and data["midpoints"] * 100 < max(0, frames - 1) * 95:
        issues.append("less than 95 percent midpoint coverage")
    if any(data.get(key, 0) > frames for key in ("gpu", "d3d11va")):
        issues.append("inconsistent device picture counts")
    return issues


def ps5_counters(data, route, fps=24, provider=None):
    """Check foreground source throughput or the four independent pane uploads."""
    def integers(obj, fields):
        if not isinstance(obj, dict) or any(type(obj.get(k)) is not int or not 0 <= obj[k] < 2**53 for k in fields):
            raise ValueError("Missing or invalid PS5 counters")

    def cadence(obj, span_ms, label):
        fields = ("cadenceWindows", "minMilliFps", "maxMilliFps")
        if not any(k in obj for k in fields):
            issues.append(f"{label} missing window timing")
            return
        integers(obj, fields)
        count, low, high = (obj[k] for k in fields)
        # A complete window ends at the first picture after five seconds.
        # Allow one millisecond for independent endpoint rounding.
        if (not count or count*5000 > span_ms+1 or count*5250+5000 < span_ms-1
                or low > high or max(abs(low-fps*1000), abs(high-fps*1000)) > 401):
            issues.append(f"{label} inconsistent or uneven window cadence")

    if provider is not None and (provider not in ("cpu", "gpu") or route not in ("neural", "neural-fast", "neural-pixel")):
        raise ValueError("Provider checks require a PS5 neural route and a CPU or GPU provider")
    integers(data, ("schema", "felReconstructed", "felBase", "displayWidth", "displayHeight"))
    if data["schema"] != 1 or not 19 <= fps <= 61 or route not in ("grid", "neural", "neural-fast", "neural-pixel", "fel"):
        raise ValueError("Invalid PS5 measurement request")
    issues = []
    if route != "grid":
        source = data.get("source")
        if source is None:
            return ["missing foreground decoder timing"]
        integers(source, ("width", "height", "frames", "fel", "midpoints", "corrections",
                          "breaks", "longestGapUs", "spanUs", "sourceSpanUs"))
        frames, span, media = source["frames"], source["spanUs"], source["sourceSpanUs"]
        cadence(source, span//1000, "foreground")
        if (source["fel"] > frames or source["corrections"] > source["midpoints"]
                or source["midpoints"] > max(0, frames-1) or source["longestGapUs"] > span):
            raise ValueError("Inconsistent foreground picture counts or timing")
        if (source["width"], source["height"]) != (3840, 2160):
            issues.append("foreground source is not UHD")
        if min(span, media) < 1800000000 or abs(span-media) > 500000 + span/200:
            issues.append("short foreground run or excessive drift")
        if source["breaks"] or not 0 < source["longestGapUs"] <= 250000:
            issues.append("interrupted foreground playback")
        if abs((frames-1) - fps*media/1000000) > 2:
            issues.append("foreground cadence mismatch")
        if route == "fel":
            if not frames or source["fel"] != frames or data["felReconstructed"] < frames:
                issues.append("incomplete foreground FEL reconstruction")
            return issues
        if source["corrections"] * 100 < max(0, frames-1) * 95:
            issues.append("less than 95 percent neural coverage")
    if route in ("neural", "neural-fast", "neural-pixel"):
        pixel = route == "neural-pixel"
        model = data.get("pixel" if pixel else "anvil")
        if model is None:
            return issues + ["no Neural Pixel samples" if pixel else "no ANVIL attempts"]
        integers(model, ("quality", "width", "height", "graphWidth", "graphHeight", "frames",
                         "aborted", "skipped", "late", "slowestUs", "totalUs", "budgetUs"))
        if (model["late"] > model["frames"] or model["aborted"] > model["frames"] or
                model["slowestUs"] > model["totalUs"] or model["totalUs"] > model["frames"] * model["slowestUs"]):
            raise ValueError("Inconsistent neural statistics")
        if (model["width"], model["height"]) != (3840, 2160):
            issues.append("source is not UHD")
        # Older schema 1 exports can establish cadence, but cannot identify the provider.
        counters = ("gpuApplied", "cpuApplied", "unavailable")
        if any(field in model for field in counters):
            integers(model, counters)
            applied = model["frames"] - model["aborted"]
            if model["gpuApplied"] + model["cpuApplied"] != applied:
                raise ValueError("Inconsistent neural provider counts")
            if model["unavailable"]:
                issues.append("neural unavailable on eligible midpoints")
            if provider and (not applied or model[provider + "Applied"] != applied):
                issues.append(f"expected all corrections on {provider.upper()}")
        elif provider:
            issues.append("missing neural provider counts")
        graph = model["graphWidth"], model["graphHeight"]
        if pixel:
            if model["quality"] != 5 or graph != (3840, 2160):
                issues.append("expected full-resolution Neural Pixel")
            if model.get("cpuApplied") != model["frames"] or model.get("gpuApplied") != 0:
                issues.append("expected a CPU blend for each Neural Pixel frame")
        elif route == "neural-fast":
            # Round each scaled input up to a whole 16-pixel dispatch tile.
            if model["quality"] not in (3, 4) or graph not in ((240, 144), (128, 80), (64, 48)):
                issues.append("expected a UHD ANVIL Fast graph")
        elif model["quality"] not in (1, 2) or graph != (3840, 2160):
            issues.append("full-size inference not measured")
        # Foreground corrections include Neural Pixel during ANVIL backoff.
        # Provider and ANVIL timing totals count only actual graph attempts.
        recovery = 0
        if "pixelRecovery" in model or "pixelRecoveryLate" in model:
            integers(model, ("pixelRecovery", "pixelRecoveryLate"))
            recovery = model["pixelRecovery"]
            if pixel or not model["pixelRecoveryLate"] <= recovery <= model["skipped"]:
                raise ValueError("Inconsistent Neural Pixel recovery counts")
        if model["frames"] - model["aborted"] + recovery != source["corrections"]:
            issues.append("inconsistent neural and foreground counts")
        if model["frames"] <= model["aborted"]:
            issues.append("no applied corrections")
        if model["aborted"] or model["skipped"] or model["late"]:
            issues.append("aborted, skipped or late corrections")
        if not model["budgetUs"] or not model["slowestUs"] or model["slowestUs"] > min(model["budgetUs"], 1000000/fps + 1):
            issues.append("neural timing missing or over budget")
        return issues
    panes = data["panes"]
    if not isinstance(panes, list) or len(panes) > 4:
        raise ValueError("Invalid PS5 pane list")
    if len(panes) != 4:
        issues.append("four measured panes required")
    if "gridOverlapMs" in data:
        integers(data, ("gridOverlapMs",))
        overlap = data["gridOverlapMs"]
        if overlap < 1800000:
            issues.append("less than 30 minutes of simultaneous four-pane playback")
    else:
        overlap = 0
        issues.append("missing simultaneous playback measurement")
    seen = set()
    for pane in panes:
        integers(pane, ("pane", "width", "height", "decoded", "submitted", "native", "directTextures",
                        "recovered", "longestGapMs", "spanMs", "sourceSpanMs"))
        index = pane["pane"]
        sent = pane["submitted"]
        span, source = pane["spanMs"], pane["sourceSpanMs"]
        cadence(pane, span, f"pane {index}")
        if (not 1 <= index <= 4 or index in seen or pane["recovered"] > 1
                or pane["directTextures"] > sent or pane["native"] > pane["decoded"]
                or sent > pane["decoded"] or pane["longestGapMs"] > span):
            raise ValueError("Inconsistent PS5 pane counters")
        seen.add(index)
        if overlap > span:
            raise ValueError("Grid overlap exceeds a pane's measured span")
        if "uhdSubmitted" in pane or "sourceBreaks" in pane:
            integers(pane, ("uhdSubmitted", "sourceBreaks"))
            if pane["uhdSubmitted"] > sent:
                raise ValueError("More UHD uploads than submitted pictures")
            if pane["uhdSubmitted"] != sent or pane["sourceBreaks"]:
                issues.append(f"pane {index} changed resolution or lost source timing")
        else:
            issues.append(f"pane {index} missing continuous UHD counters")
        if (pane["width"], pane["height"]) != (3840, 2160):
            issues.append(f"pane {index} is not UHD")
        if pane["recovered"] or sent != pane["decoded"]:
            issues.append(f"pane {index} decoder recovery or incomplete submissions")
        # The native clock excludes the first texture allocation and starts
        # at the second upload, giving submitted - 2 intervals.
        if min(span, source) < 1800000 or abs(source-span) > 500 + span/200:
            issues.append(f"pane {index} short run or excessive drift")
        if abs((sent-2) - fps*source/1000) > 2:
            issues.append(f"pane {index} cadence mismatch")
        if not pane["longestGapMs"] or pane["longestGapMs"] > 250:
            issues.append(f"pane {index} missing timing or long upload gap")
    return issues


def check_grid(data, timing, fps=24, require=()):
    """Review all active panes alongside the timed run. Never count system clocks as decoded frames."""
    device = data["platform"]
    if device != timing["platform"] or type(data["schema"]) is not int or data["schema"] != 1:
        raise ValueError("Mismatched reports or invalid schema")
    if type(fps) not in (int, float) or not 19 <= fps <= 61:
        raise ValueError("Invalid frame rate")
    issues = soak(timing, "grid") + check_pair(data, timing, fps)
    if any(key not in PROCESSING_REQUIREMENTS for key in require):
        raise ValueError("Unknown pane processing requirement")
    if timing["breaks"] or timing["observedMs"] != timing["grid4kMs"]:
        issues.append("timing interrupted or mixed playback paths during this session")
    counts = []
    expected = {"schema", "platform", "panes"} | session_fields(data)
    swaps = {"hdrSwaps", "hdrSwapFailures"}
    routes = {"hevcHardware", "hevcSoftware", "tenBit", "baseTenBit", "nativeHdr",
              "hdrFallbacks", "toneMapped", "unmappedTenBit"}
    measured = device == "switch2" and bool(swaps.intersection(data))
    if device == "switch2":
        expected.add("audioPane")
        if measured:
            expected.update(swaps)
            if any(type(data.get(k)) is not int or not 0 <= data[k] < 2**63 for k in swaps):
                raise ValueError("Invalid HDR swap counters")
        grid_fields = {"hdrGridSwaps", "hdrGridLongestGapMs"}
        if grid_fields.intersection(data):
            expected.update(grid_fields)
            if not measured or any(type(data.get(k)) is not int or not 0 <= data[k] < 2**32
                                   for k in grid_fields):
                raise ValueError("Invalid four-pane HDR swap counters")
            swaps_in_window = data["hdrGridSwaps"]
            if swaps_in_window > data["hdrSwaps"]:
                raise ValueError("Four-pane HDR swaps exceed all HDR swaps")
            if "nativeHdr" in require:
                if swaps_in_window + 2 < fps * timing["grid4kMs"] / 1000:
                    issues.append("too few simultaneous four-pane HDR swaps")
                if not 0 < data["hdrGridLongestGapMs"] <= 250:
                    issues.append("missing or interrupted four-pane HDR presentations")
        elif "nativeHdr" in require:
            issues.append("missing four-pane HDR swap measurements")
    panes = data["panes"]
    if set(data) != expected or not isinstance(panes, list) or not 1 <= len(panes) <= 4:
        raise ValueError("Invalid pane list")
    if len(panes) != 4:
        issues.append("four active panes required")
    indices = set()
    for slot, row in enumerate(panes):
        if not isinstance(row, dict):
            raise ValueError("Invalid pane")
        if device == "switch2":
            index = row["index"]
            if type(index) is not int or not 0 <= index < 4 or index in indices:
                raise ValueError("Invalid or duplicate pane index")
            indices.add(index)
            fields = {"index", "width", "height", "decoded", "shown", "fel", "rpuOnly",
                      "dropped", "midpoints", "midpointMisses"}
            if measured:
                fields.update(routes)
            if set(row) != fields:
                raise ValueError("Invalid presenter counters")
            values = {k: v for k, v in row.items() if k not in ("index", "width", "height")}
            if measured:
                # Session totals still cover each pane’s individual startup.
                values.update({k: data[k] for k in swaps})
            values.update(seeks=0, rebuffers=0, serverConverted=0, elapsedMs=0)
            width, height, count = row["width"], row["height"], row["shown"]
        else:
            index = slot
            route = row["route"]
            if (route not in ("system", "server", "embedded", "failed", "opening")
                    or not {"route", "softwareRetry"} <= set(row) <= {"route", "softwareRetry", "decoder"}
                    or type(row["softwareRetry"]) is not bool):
                raise ValueError("Invalid Xbox pane route")
            if row["softwareRetry"]:
                issues.append(f"pane {index+1} retried in software")
            if route != "embedded":
                issues.append(f"pane {index+1} ended on {route}")
            if "decoder" not in row and route != "embedded":
                continue
            values = row["decoder"]
            if not isinstance(values, dict) or set(values) != {"width", "height", "profile", "sourceFrames", "fel",
                    "rpuOnly", "midpoints", "d3d11va", "gpu", "overBudget", "peakUs"}:
                raise ValueError("Invalid decoder counters")
            width, height, count = values["width"], values["height"], values["sourceFrames"]
        for issue in counters(dict(values, schema=1, platform=device, error=0), require, pane=True):
            issues.append(f"pane {index+1} {issue}")
        if device == "xbox":
            if values["peakUs"] == 0 or values["peakUs"] > 1000000 / fps + 1:
                issues.append(f"pane {index+1} missing or over-budget decoder timing")
            if any(values[k] > count for k in ("d3d11va", "gpu")):
                issues.append(f"pane {index+1} inconsistent device picture counts")
            if "fel" in require and values["profile"] != 7:
                issues.append(f"pane {index+1} wrong Dolby Vision profile")
        for issue in check_picture_window(timing, fps, index, count):
            issues.append(f"pane {index+1} {issue}")
        counts.append(count)
        if type(width) is not int or type(height) is not int or width <= 0 or height <= 0:
            raise ValueError("Invalid pane dimensions")
        if (width, height) != (3840, 2160):
            issues.append(f"pane {index+1} is not UHD")
        # Counts cover the whole playback. Allow one picture at either
        # sample boundary, but reject a slow decoder on a fast source.
        if count + 2 < fps * timing["grid4kMs"] / 1000:
            issues.append(f"pane {index+1} has too few frames for the declared cadence")
    # Early panes can be playing while the user adds the others. Compare
    # the shortest count to the common window, allowing a sample on either
    # edge. For the 31-minute fixture the first pane can lead by up to a minute.
    if len(counts) == 4:
        ceiling = (timing["observedMs"] + 13000) * fps / 1000 + 2
        if min(counts) > ceiling:
            issues.append("too many frames for the measured grid interval")
        if max(counts) > ceiling + 60 * fps:
            issues.append("pane count exceeds the one-minute setup allowance")
    if device == "switch2" and (0 not in indices or type(data["audioPane"]) is not int
                                or data["audioPane"] not in indices):
        raise ValueError("Invalid audio or primary pane")
    return issues


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="action", required=True)
    pack = commands.add_parser("pack")
    pack.add_argument("out", type=Path)
    pack.add_argument("--revision", required=True)
    server = commands.add_parser("serve")
    server.add_argument("--bind", default="127.0.0.1")
    server.add_argument("--port", type=int, default=8068)
    server.add_argument("--origin", help="HTTPS origin seen by the device, for absolute M3U, RSS, Atom and live TS tests")
    server.add_argument("--cert", type=Path, help="PEM chain for direct TLS. Omit when using an HTTPS reverse proxy.")
    server.add_argument("--key", type=Path, help="PEM key for direct TLS")
    generated = server.add_mutually_exclusive_group()
    generated.add_argument("--grid", choices=("hevc", "h264", "pq"), help="Four distinct 31-minute UHD videos with audio")
    generated.add_argument("--long", choices=("hevc", "h264"), help="Build and serve a temporary 31-minute UHD test")
    encoders = commands.add_parser("encoders", help="Check redacted conversion release observations")
    encoders.add_argument("platform")
    encoders.add_argument("file", type=Path)
    stats = commands.add_parser("counters")
    stats.add_argument("file", type=Path)
    stats.add_argument("--expect", nargs="+", choices=("fel", "rpuOnly", "tenBit", "baseTenBit", "hevcHardware", "hevcSoftware", "toneMapped", "nativeHdr", "d3d11va", "gpu", "midpoints"), default=[])
    ps5 = commands.add_parser("ps5", help="Review an exported PS5 playback diagnostics file")
    ps5.add_argument("file", type=Path)
    ps5.add_argument("--expect", choices=("fel", "neural", "neural-fast", "neural-pixel", "grid"), required=True)
    ps5.add_argument("--provider", choices=("gpu", "cpu"), help="Require all neural corrections from one provider")
    ps5.add_argument("--fps", type=float, default=24, help="Source frame rate for the foreground title or all four panes")
    single = commands.add_parser("single", help="Compare single-player processing counters with a continuous UHD run")
    single.add_argument("counters", type=Path)
    single.add_argument("timing", type=Path)
    single.add_argument("--expect", choices=("fel", "neural", "hevc"), required=True)
    single.add_argument("--fps", type=float, required=True, help="Actual source cadence before interpolation")
    single.add_argument("--require", nargs="+", choices=PROCESSING_REQUIREMENTS, default=[])
    grid_check = commands.add_parser("grid", help="Review a four-pane UHD run against its timed report")
    grid_check.add_argument("panes", type=Path)
    grid_check.add_argument("timing", type=Path)
    grid_check.add_argument("--fps", type=float, default=24, help="Source cadence shared by all four clips")
    grid_check.add_argument("--require", nargs="+", choices=PROCESSING_REQUIREMENTS, default=[],
                            help="Require each processing path on every picture in all four panes")
    timed = commands.add_parser("soak")
    timed.add_argument("file", type=Path)
    timed.add_argument("--expect", choices=RUNS, required=True)
    hdmi = commands.add_parser("hdmi")
    hdmi.add_argument("csv", type=Path)
    hdmi.add_argument("--seconds", type=int, required=True)
    matrix = commands.add_parser("matrix", help="Compare one hardware report per distribution")
    matrix.add_argument("reports", type=Path, nargs="*")
    check = commands.add_parser("check")
    check.add_argument("report", type=Path)
    args = parser.parse_args()
    if args.action == "pack":
        root = HERE.parents[1]
        catalog = json.loads((root / "docs/product/capabilities.json").read_text(encoding="utf-8"))
        out = args.out
        out.mkdir()
        media(out / "media")
        (out / "reports").mkdir()
        templates = dict(reports(catalog))
        editions = dict(edition_reports(catalog, templates))
        (out / "editions").mkdir()
        for edition, data in editions.items():
            write_json(out / "editions" / (edition + ".json"), data)
        (out / "encoders").mkdir()
        for platform, data in templates.items():
            write_json(out / "encoders" / (platform + ".json"), encoder_form(platform))
            write_json(out / "reports" / (platform + ".json"), data)
        shutil.copy2(__file__, out)
        shutil.copy2(root / "scripts/dv_lab.py", out)
        shutil.copy2(root / "scripts/motion/qualify_dolby_motion.py", out)
        shutil.copy2(root / "docs/maintainers/console-hardware.md", out / "README.md")
        write_json(out / "manifest.json", {"revision": args.revision, "catalog": catalog["revision"], "templates": templates, "editions": editions,
                   "media": {p.name: digest(p) for p in sorted((out / "media").iterdir())}})
        with serve_files(out.resolve(), json.loads((out / "manifest.json").read_text()), "127.0.0.1", 0):
            pass
    elif args.action == "encoders":
        manifest = json.loads((HERE / "manifest.json").read_text())
        if args.platform not in manifest["templates"]:
            raise ValueError("Unknown platform for this kit")
        issues = check_encoders(args.platform, json.loads(args.file.read_text(encoding="utf-8-sig")))
        print(json.dumps({"platform": args.platform, "kitRevision": manifest["revision"], "review": issues,
                          "evidence": "Operator observations only", "physicalOutputVerified": False}, indent=2))
        return 2 if issues else 0
    elif args.action == "matrix":
        manifest = json.loads((HERE / "manifest.json").read_text())
        results = edition_matrix(manifest["editions"], (json.loads(p.read_text(encoding="utf-8-sig")) for p in args.reports))
        print(json.dumps(results, indent=2))
        return 2 if any(value["status"] != "recorded" for value in results.values()) else 0
    elif args.action == "ps5":
        data = json.loads(args.file.read_text(encoding="utf-8-sig"))
        issues = ps5_counters(data, args.expect, args.fps, args.provider)
        evidence = "Pane submissions and timing" if args.expect == "grid" else "Foreground decoder timing and source picture counts"
        print(json.dumps({"review": issues, "route": args.expect, "provider": args.provider,
                          "evidence": evidence, "physicalOutputVerified": False}, indent=2))
        return 2 if issues else 0
    elif args.action == "single":
        data = json.loads(args.counters.read_text(encoding="utf-8-sig"))
        timing = json.loads(args.timing.read_text(encoding="utf-8-sig"))
        issues = check_single(data, timing, args.expect, args.fps, args.require)
        print(json.dumps({"review": issues, "sourceFps": args.fps, "route": args.expect,
                          "continuousMs": timing.get(RUNS[args.expect], 0), "physicalOutputVerified": False}, indent=2))
        return 2 if issues else 0
    elif args.action == "grid":
        panes = json.loads(args.panes.read_text(encoding="utf-8-sig"))
        timing = json.loads(args.timing.read_text(encoding="utf-8-sig"))
        issues = check_grid(panes, timing, args.fps, args.require)
        print(json.dumps({"review": issues, "sourceFps": args.fps, "physicalOutputVerified": False}, indent=2))
        return 2 if issues else 0
    elif args.action == "soak":
        data = json.loads(args.file.read_text(encoding="utf-8-sig"))
        issues = soak(data, args.expect)
        print(json.dumps({"timing": data, "review": issues, "evidence":
                          "Timeline only" if args.expect.endswith("-clock") else "Application frame counts and timeline",
                          "physicalOutputVerified": False}, indent=2))
        return 2 if issues else 0
    elif args.action == "counters":
        data = json.loads(args.file.read_text(encoding="utf-8-sig"))
        issues = counters(data, args.expect)
        print(json.dumps({"counters": data, "review": issues}, indent=2))
        return 2 if issues else 0
    elif args.action == "hdmi":
        if args.seconds < 2:
            raise ValueError("Specify at least two seconds of measured playback")
        if (HERE / "qualify_dolby_motion.py").is_file():
            from qualify_dolby_motion import hdmi_result
        else:
            sys.path.insert(0, str(HERE.parent / "motion"))
            from qualify_dolby_motion import hdmi_result
        result = hdmi_result(args.csv, args.seconds, 0.5)
        print(json.dumps(result))
        return 0 if result["status"] == "dolby-vsif-observed" else 2
    elif args.action == "serve":
        with tempfile.TemporaryDirectory() as work:
            extra = (args.long, Path(work)) if args.long else None
            grid = (args.grid, Path(work)) if args.grid else None
            manifest = json.loads((HERE / "manifest.json").read_text())
            tls = None
            if args.cert or args.key:
                if not args.cert or not args.key or not args.origin:
                    parser.error("Direct HTTPS requires --cert, --key and --origin")
                tls = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
                tls.minimum_version = ssl.TLSVersion.TLSv1_2
                tls.load_cert_chain(args.cert, args.key)
            with serve_files(HERE, manifest, args.bind, args.port, extra, args.origin, tls, grid) as http:
                first = "soak.mp4" if args.long else "sync.mp4"
                base = args.origin or f"http://{args.bind}:{http.server_port}"
                if grid:
                    for n in range(1,5):
                        print(f"Pane {n} at {base}/grid-{n}.mp4", flush=True)
                else:
                    print(f"Serving fixtures at {base}/{first}", flush=True)
                http.serve_forever()
    else:
        report = json.loads(args.report.read_text(encoding="utf-8"))
        platform = report["platform"]
        if not re.fullmatch("[A-Za-z0-9]+", platform):
            raise ValueError("Invalid platform")
        manifest = json.loads((HERE / "manifest.json").read_text(encoding="utf-8"))
        edition = f'{platform}-{report["distribution"]}'
        if "coverage" in report:
            template = manifest["editions"][edition]
        else:
            if platform != "freebsd" and edition not in manifest["editions"]:
                raise ValueError("Unknown platform and distribution combination")
            template = manifest["templates"][platform]
        blockers = validate(template, report)
        print("Recorded observations only. External hardware evidence requires review.")
        if blockers:
            print("Not passed:", ", ".join(blockers))
            return 2
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, KeyError, ValueError, TypeError, AttributeError) as error:
        sys.exit(f"Cannot complete hardware check — {error}")
