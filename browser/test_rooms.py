"""Exercise two browser players against an isolated Open Watch Party fixture.

Run python3 browser/test_rooms.py PATH_TO_SITE PATH_TO_KIT after building
the browser player. Requires Python Playwright with Chromium and FFmpeg.
"""
import functools
import http.server
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import threading
import time
import zipfile


def now():
    return int(time.monotonic() * 1000)


class Relay:
    def __init__(self):
        self.clients = {}
        self.controls = []
        self.media = None
        self.room = dict(code="23A456", rev=1, epoch=0, phase="idle", rate=1, locked=False,
                         control="host", waitingOn=[], positionMs=0, atMs=now(), participants=[])

    def update(self):
        self.room["rev"] += 1
        for ws in self.clients.values():
            ws.send(json.dumps(dict(self.room, type="room", media=self.media)))

    def connect(self, ws):
        assert ws.url == "wss://na.relay.openwatch.party/v1/ws"

        def receive(raw):
            msg = json.loads(raw)
            kind = msg["type"]
            assert "://" not in raw and "blob:" not in raw
            if kind == "ping":
                ws.send(json.dumps(dict(type="pong", id=msg["id"], serverTime=now())))
            elif kind in ("create", "join"):
                peer = msg["name"]
                assert (kind == "create") == (peer == "Owner")
                if kind == "join":
                    assert msg["code"] == "23A456"
                self.clients[peer] = ws
                self.room["participants"].append(dict(peerId=peer, name=peer, player="idle",
                                                      connected=True, host=peer == "Owner"))
                ws.send(json.dumps(dict(type="joined", room=self.room, media=self.media, code="23A456",
                                        you=dict(peerId=peer, token="a"*43), serverTime=now())))
                self.update()
            elif kind == "setMedia":
                assert self.clients["Owner"] is ws
                self.media = msg["media"]
                assert set(self.media) == {"title", "durationMs", "kind"} and self.media["title"] == "Pulse"
                self.room.update(phase="paused", epoch=1, positionMs=msg["positionMs"], atMs=now())
                self.update()
            elif kind in ("play", "pause", "seek"):
                assert self.clients["Owner"] is ws
                if kind != "seek":
                    self.room["phase"] = "playing" if kind == "play" else "paused"
                self.room.update(positionMs=msg.get("positionMs", self.room["positionMs"]),
                                 atMs=now() + (180 if kind == "play" else 0))
                self.controls.append(kind)
                self.update()
            else:
                assert kind in ("status", "leave")

        ws.on_message(receive)


def until(page, predicate):
    deadline = time.monotonic() + 8
    while time.monotonic() < deadline:
        if page.evaluate(predicate):
            return
        page.wait_for_timeout(50)
    raise AssertionError((predicate, page.locator("#room-status").text_content()))


def exercise(browser, site, clip):
    relay = Relay()
    pages = []
    errors = []
    for name in ["Owner", "Viewer"]:
        page = browser.new_page()
        pages.append(page)
        page.on("pageerror", lambda error: errors.append(str(error)))
        page.set_default_timeout(8000)
        page.route_web_socket("**/*", relay.connect)
        page.goto(site)
        page.set_input_files("#local-file", clip)
        until(page, "document.querySelector('video').currentTime > 0.05")
        if name == "Owner":
            page.get_by_text("Multiview", exact=True).click()
            for _ in range(3):
                page.set_input_files("#panes-file", clip)
            until(page, "document.querySelectorAll('video').length === 4 && "
                        "Array.from(document.querySelectorAll('video')).every(v => v.currentTime > 0.05)")
            assert page.locator("#panes-file").is_disabled()
            page.select_option("#panes-list", "2")
            page.click("#panes-audio")
            assert page.locator("video").evaluate_all("vs => vs.map(v => v.muted)") == [True, True, False, True]
            page.click("#panes-remove")
            assert page.locator("video").evaluate_all("vs => vs.map(v => v.muted)") == [False, True, True]
            page.click("#panes-clear")
            assert page.locator("video").count() == 1
            page.get_by_text("Multiview", exact=True).click()
            print("Four videos, audio selection, removal and cleanup passed")
        page.get_by_text("Watch Together", exact=True).click()
        page.fill("#room-name", name)
        page.fill("#room-title", "Pulse")
        if name == "Viewer":
            page.fill("#room-code", "23a-456")
        page.get_by_text("Host or join", exact=True).click()
        until(page, "document.querySelector('#room-status').textContent.includes('23A456')")
    owner, viewer = pages
    until(owner, "document.querySelector('#room-status').textContent.includes('2 connected')")
    owner.click("#toggle")
    until(viewer, "!document.querySelector('video').paused")
    owner.click("#toggle")
    until(viewer, "document.querySelector('video').paused")
    owner.locator("video").evaluate("v => { v.currentTime = 6; }")
    until(viewer, "Math.abs(document.querySelector('video').currentTime - 6) < 0.2")
    assert relay.controls == ["play", "pause", "seek"], relay.controls
    owner.evaluate("for (let i = 0; i < 2; i++) document.querySelector('#toggle').click()")
    until(owner, "document.querySelector('video').paused")
    owner.wait_for_timeout(550)
    assert relay.controls == ["play", "pause", "seek", "play", "pause"], relay.controls
    assert viewer.evaluate("document.querySelector('video').paused")
    for page in pages:
        page.click("#room-leave")
        assert not page.locator("#room-leave").is_visible()
        page.close()
    assert not errors, errors
    print("Two-browser host, join, play, pause, seek and leave passed")


def exercise_reader(browser, site, kit, tmp, clip):
    page = browser.new_page()
    page.set_default_timeout(6000)
    page.goto(site)
    page.set_input_files("#local-file", clip)
    until(page, "document.querySelector('video').currentTime > 0.05")
    page.click("#toggle")
    page.get_by_text("Subtitles", exact=True).click()
    page.set_input_files("#caption-file", Path(kit)/"media/sync.srt")
    page.get_by_text("2 captions loaded").wait_for()
    page.locator("video").evaluate("v => { v.currentTime = 1.5; }")
    until(page, "document.querySelector('#captions').textContent === 'One second'")
    page.locator("video").evaluate("v => { v.currentTime = 6.5; }")
    until(page, "document.querySelector('#captions').textContent === 'Six seconds'")
    page.get_by_role("spinbutton", name="Delay in seconds").fill("2")
    page.get_by_role("spinbutton", name="Delay in seconds").blur()
    until(page, "document.querySelector('#captions').textContent === ''")
    page.locator("video").evaluate("v => { v.currentTime = 8.5; }")
    until(page, "document.querySelector('#captions').textContent === 'Six seconds'")
    page.get_by_text("Remove subtitles").click()
    assert not page.locator("#captions").text_content()
    page.set_input_files("#caption-file", {"name":"dialogue.ass","mimeType":"text/plain","buffer":
        br"[Events]" + b"\n" + br"Dialogue: 0,0:00:06.00,0:00:07.00,Default,,0,0,0,,{\b1}One,\Ntwo"})
    until(page, "document.querySelector('#captions').textContent === 'One,\\ntwo'")
    page.get_by_text("Remove subtitles").click()
    print("SRT and ASS captions, seeking, delay and removal passed")
    page.get_by_text("Read on this device").click()
    def select(file):
        page.set_input_files("#book-file", file)
        page.wait_for_selector("#reader[open]")
    def close():
        page.click("#reader button:last-child")
        page.wait_for_selector("#reader[open]", state="hidden")
    for book in ["text.txt","pages.cbz"]:
        path = Path(kit) / "media" / book
        select(path)
        until(page, "document.querySelector('#reader span').textContent.startsWith('1 /')")
        page.get_by_role("button",name="Next",exact=True).last.click()
        until(page, "document.querySelector('#reader span').textContent.startsWith('2 /')")
        close()
        select(path)
        until(page, "document.querySelector('#reader span').textContent.startsWith('2 /')")
        if book == "pages.cbz":
            page.wait_for_selector("#reader canvas")
            pixel = page.locator("#reader canvas").evaluate("c => [...c.getContext('2d').getImageData(20,20,1,1).data]")
            assert pixel[1] > pixel[0]+50 and pixel[1] > pixel[2]+50
        else:
            assert "Paragraph" in page.locator("#reader article").text_content()
        close()
    epub = Path(tmp) / "sample.epub"
    with zipfile.ZipFile(epub,"w",zipfile.ZIP_DEFLATED) as z:
        z.writestr("META-INF/container.xml", '<container><rootfiles><rootfile full-path="OPS/test.opf"/></rootfiles></container>')
        z.writestr("OPS/test.opf", '<package><manifest><item id="chapter" media-type="application/xhtml+xml" href="1.xhtml"/>'
                   '</manifest><spine><itemref idref="chapter"/></spine></package>')
        z.writestr("OPS/1.xhtml", '<html xmlns="http://www.w3.org/1999/xhtml"><body><p>Chapter one</p>'
                   '<script>document.title="unsafe"</script></body></html>')
    select(epub)
    until(page, "document.querySelector('#reader article').textContent === 'Chapter one'")
    close()
    page.set_input_files("#book-file", {"name":"bad.cbz","mimeType":"application/zip","buffer":b"bad archive"})
    page.get_by_text("Try a UTF-8", exact=False).wait_for()
    assert not page.locator("#reader").is_visible()
    page.close()
    print("Book pagination, resume, CBZ pixels, EPUB text and invalid archives passed")


def exercise_remote_files(browser, site, kit, clip, vega=False):
    page = browser.new_page()
    page.set_default_timeout(8000)
    base = "https://files.example/"
    def serve(route):
        req = route.request
        assert not any(k in req.all_headers() for k in ("authorization", "cookie", "referer"))
        filename = req.url.split("/")[-1]
        if filename == "feed.xml":
            route.fulfill(body="""<rss><channel>
                <item><title>Other</title><enclosure url="other.mp3" type="audio/mpeg"/></item>
                <item><title>Pulse</title><enclosure url="pulse.mp3" type="audio/mpeg"/></item>
                </channel></rss>""", content_type="application/rss+xml", headers={"Access-Control-Allow-Origin": "*"})
            return
        if filename == "other.mp3":
            filename = "pulse.mp3"
        if filename == "test.webm":
            path = clip
        else:
            assert filename in ("sync.srt", "pages.cbz", "text.txt", "pulse.mp3")
            path = Path(kit)/"media"/filename
        route.fulfill(path=path, headers={"Access-Control-Allow-Origin": "*"})
    page.route(base + "**", serve)
    page.goto(site)
    if vega:
        assert not page.locator("#book-file").is_visible()
        page.fill("#url", base + "test.webm")
        page.locator("#open button").first.click()
    else:
        page.set_input_files("#local-file", clip)
    until(page, "document.querySelector('video').currentTime > 0.05")
    page.get_by_text("Subtitles", exact=True).click()
    page.fill("#caption-url", base + "sync.srt")
    page.get_by_role("button", name="Load subtitles").click()
    page.get_by_text("2 captions loaded").wait_for()
    assert not page.input_value("#caption-url")
    page.get_by_text("Read on this device").click()
    page.fill("#book-name", "Fixture book")
    for filename in ("text.txt", "pages.cbz"):
        page.fill("#book-url", base + filename)
        page.get_by_role("button", name="Open book").click()
        page.wait_for_selector("#reader[open]")
        if filename.endswith(".cbz"):
            page.wait_for_selector("#reader canvas")
        else:
            until(page, "document.querySelector('#reader article').textContent.includes('Paragraph')")
        page.click("#reader button:last-child")
    for address in ("http://files.example/text.txt", "https://invalid@files.example/test.txt", base + "bad.exe"):
        page.fill("#book-url", address)
        page.get_by_role("button", name="Open book").click()
        page.get_by_text("Check the file type", exact=False).wait_for()
    page.get_by_text("Saved media, playlists and podcasts", exact=True).click()
    page.select_option("#sources-kind", "feed")
    page.fill("#sources-name", "News")
    page.fill("#sources-url", base + "feed.xml")
    page.locator("#sources-form button").first.click()
    page.click("#sources-queue")
    until(page, "document.querySelector('video').src.endsWith('other.mp3') && document.querySelector('video').currentTime > 0.1")
    page.evaluate("document.querySelector('video').playbackRate = 4")
    until(page, "document.querySelector('video').src.endsWith('pulse.mp3') && document.querySelector('video').currentTime > 0.1")
    page.fill("#sources-filter", "pulse")
    assert page.locator("#sources-tracks option").all_text_contents() == ["Pulse"]
    page.click("#sources-download")
    until(page, "document.querySelector('#offline-list').length === 1")
    assert "Pulse" in page.locator("#offline-list").text_content()
    page.click("#offline-play")
    until(page, "document.querySelector('video').currentTime > 0.1 && document.querySelector('video').src.startsWith('blob:')")
    page.evaluate("const v = document.querySelector('video'); v.pause(); v.currentTime = 5")
    until(page, "!document.querySelector('video').seeking")
    page.reload()
    page.route(base + "**", lambda route: route.abort())
    page.get_by_text("Read on this device").click()
    page.click("#book-read")
    until(page, "document.querySelector('#reader article').textContent.includes('Paragraph')")
    page.click("#reader button:last-child")
    page.click("#book-delete")
    until(page, "document.querySelector('#book-shelf').length === 0")
    page.get_by_text("Saved media, playlists and podcasts", exact=True).click()
    page.click("#offline-play")
    until(page, "document.querySelector('video').currentTime > 0.1 && !document.querySelector('video').seeking")
    assert page.evaluate("document.querySelector('video').currentTime") >= 4.8
    page.click("#offline-remove")
    until(page, "document.querySelector('#offline-list').length === 0")
    page.evaluate("document.querySelector('video').pause()")
    page.reload()
    until(page, "!document.querySelector('#offline-controls').hidden")
    assert page.locator("#offline-list option").count() == 0
    assert "files.example" not in page.evaluate("JSON.stringify(localStorage)")
    page.close()
    print("HTTPS reader, captions, RSS, offline storage, resume and credential isolation passed")


def exercise_recording(browser, site, kit, tmp):
    from base64 import b64decode
    page = browser.new_page()
    page.set_default_timeout(10000)
    base = "https://media.example/"
    expected = ["sample.m3u8"] + [f"sample{i}.ts" for i in range(6)]
    requests = []

    def serve(route):
        request = route.request
        assert not set(request.all_headers()) & {"cookie", "authorization", "referer"}
        name = request.url[len(base):]
        assert name in expected
        requests.append(name)
        route.fulfill(path=Path(kit)/"media"/name, headers={"Access-Control-Allow-Origin": "*"})

    page.route(base + "**", serve)
    page.goto(site)
    page.get_by_text("Saved media, playlists and podcasts", exact=True).click()
    page.select_option("#sources-kind", "media")
    page.fill("#sources-name", "Pattern")
    page.fill("#sources-url", base + "sample.m3u8")
    page.click("#sources-save")
    page.locator("#sources-list option").first.wait_for(state="attached")
    page.fill("#offline-delay", "1")
    page.click("#offline-record")
    page.get_by_role("button", name="Cancel timer").click()
    page.get_by_text("Timer cancelled.", exact=True).wait_for()
    assert not requests and not page.locator("#offline-list option").count()
    page.fill("#offline-delay", "0")
    page.click("#offline-record")
    page.locator("#offline-list option").first.wait_for(state="attached")
    assert requests == expected
    page.route(base + "**", lambda route: route.abort())
    # Check the actual offline blob even on Chromium builds without AVC decoding.
    data = page.evaluate("""async () => {
      const request = indexedDB.open("pleazyng.offline");
      return new Promise((resolve, reject) => {
        request.onsuccess = () => {
          const read = request.result.transaction("media").objectStore("media").getAll();
          read.onsuccess = () => {
            const reader = new FileReader();
            reader.onload = () => resolve(reader.result);
            reader.onerror = reject;
            reader.readAsDataURL(read.result[0].blob);
            request.result.close();
          };
          read.onerror = reject;
        };
        request.onerror = reject;
      });
    }""")
    assert data.startswith("data:video/mp4;base64,")
    output = Path(tmp)/"recording.mp4"
    output.write_bytes(b64decode(data.split(",", 1)[1]))
    probe = json.loads(subprocess.check_output(["ffprobe", "-v", "error", "-show_entries",
                       "stream=codec_name:format=duration", "-of", "json", output]))
    assert {track["codec_name"] for track in probe["streams"]} == {"h264", "aac"}, probe
    assert abs(float(probe["format"]["duration"]) - 12) < 0.15, probe
    if page.evaluate("""!!document.createElement('video').canPlayType('video/mp4; codecs="avc1.42E01E"')"""):
        page.click("#offline-play")
        until(page, "document.querySelector('video').currentTime > 0.1 && document.querySelector('video').src.startsWith('blob:')")
    page.click("#offline-remove")
    until(page, "document.querySelector('#offline-list').length === 0")
    page.close()
    print("Recording timer cancellation, HLS capture, offline AVC/AAC MP4 and deletion passed")


def exercise_games(browser, site):
    page = browser.new_page()
    page.add_init_script("window.open = (...args) => window.opened = args")
    page.goto(site)
    page.get_by_text("Play a game", exact=True).click()
    link = "https://games.example/#" + "a" * 64
    page.fill("#game-name", "Night race")
    page.fill("#game-link", link)
    page.click("#game button")
    assert page.evaluate("window.opened") == [link, "_blank", "noopener,noreferrer"]
    page.click("#game-list button:text-is('Favorite')")
    page.fill("#game-search", "nothing")
    assert "No matching" in page.inner_text("#game-list")
    page.fill("#game-search", "race")
    page.select_option("#game-filter", "favorites")
    page.evaluate("window.opened = null")
    page.click("#game-list button:text-is('Play')")
    assert page.evaluate("window.opened[0]") == link
    saved = page.evaluate("JSON.stringify(localStorage)")
    assert "Night race" in saved and "games.example" not in saved and "a" * 64 not in saved
    page.reload()
    page.get_by_text("Play a game", exact=True).click()
    page.click("#game-list button:text-is('Connect')")
    assert page.input_value("#game-name") == "Night race" and not page.input_value("#game-link")
    page.fill("#game-link", "https://games.example/#bad")
    page.click("#game button")
    assert not page.evaluate("window.opened")
    page.click("#game-list button:text-is('Remove')")
    assert "Night race" not in page.evaluate("JSON.stringify(localStorage)")
    page.close()
    print("Game favorites, launch isolation, search, private invites, reconnection and removal passed")


def main(site, kit):
    from playwright.sync_api import sync_playwright
    from test_podcasts import exercise_podcasts
    from test_library_playback import exercise_library_playback
    static = functools.partial(http.server.SimpleHTTPRequestHandler, directory=site)
    with tempfile.TemporaryDirectory() as tmp, http.server.ThreadingHTTPServer(("127.0.0.1", 0), static) as server:
        # Chromium builds may lack the H.264 decoder. Use a local WebM test copy.
        clip = Path(tmp) / "clip.webm"
        subprocess.run(["ffmpeg", "-v", "error", "-i", Path(kit)/"media/sync.mp4", "-an", "-vf", "scale=320:-2",
                        "-c:v", "libvpx", "-deadline", "realtime", clip], check=True)
        threading.Thread(target=server.serve_forever, daemon=True).start()
        try:
            with sync_playwright() as p:
                browser = p.chromium.launch(executable_path=os.environ.get("CHROME"),
                                            args=["--autoplay-policy=no-user-gesture-required"])
                exercise(browser, f"http://127.0.0.1:{server.server_port}/", clip)
                exercise_library_playback(browser, f"http://127.0.0.1:{server.server_port}/", clip, until)
                exercise_podcasts(browser, f"http://127.0.0.1:{server.server_port}/", kit)
                exercise_games(browser, f"http://127.0.0.1:{server.server_port}/")
                exercise_recording(browser, f"http://127.0.0.1:{server.server_port}/", kit, tmp)
                exercise_reader(browser, f"http://127.0.0.1:{server.server_port}/", kit, tmp, clip)
                exercise_remote_files(browser, f"http://127.0.0.1:{server.server_port}/", kit, clip)
                browser.close()
        finally:
            server.shutdown()


if __name__ == "__main__":
    main(*sys.argv[1:])
