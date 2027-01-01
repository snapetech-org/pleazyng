"""Exercise the packaged library player using synthetic media and a local stub."""

from urllib.parse import parse_qs, urlsplit


def exercise_library_playback(browser, site, clip, until):
    page = browser.new_page()
    page.set_default_timeout(10000)
    origin = "https://library.example"
    selected = "edition/one+two&x=1"
    reports, stream_queries, errors = [], [], []
    events = []
    page.on("pageerror", lambda error: errors.append(str(error)))
    headers = {"Access-Control-Allow-Origin": "*", "Access-Control-Allow-Headers": "Authorization, Content-Type",
               "Access-Control-Allow-Methods": "GET, POST, OPTIONS"}

    def serve(route):
        request = route.request
        url = urlsplit(request.url)
        if request.method == "OPTIONS":
            route.fulfill(status=204, headers=headers)
            return
        events.append(url.path)
        if url.path == "/Users/AuthenticateByName":
            route.fulfill(json={"AccessToken": "fixture", "User": {"Id": "viewer"}}, headers=headers)
        elif url.path == "/Items":
            route.fulfill(json={"Items": [{"Id": "film", "Name": "Session test", "RunTimeTicks": 120000000,
                                          "MediaSources": [{"Id": selected}]}]}, headers=headers)
        elif url.path == "/Videos/film/stream":
            stream_queries.append(parse_qs(url.query))
            route.fulfill(path=clip, content_type="video/webm", headers=headers)
        elif url.path.startswith("/Sessions/Playing"):
            assert "fixture" in request.headers["authorization"] and not url.query
            reports.append((url.path, request.post_data_json))
            route.fulfill(status=204, headers=headers)
        elif url.path == "/Sessions/Logout":
            route.fulfill(status=204, headers=headers)
        else:
            errors.append(url.path)
            route.abort()

    try:
        page.route(origin + "/**", serve)
        page.goto(site)
        page.click('[data-provider="Jellyfin"]')
        page.fill("#server", origin)
        page.fill("#username", "viewer")
        page.click("#signin")
        page.wait_for_selector("#videos option", state="attached")
        with page.expect_request(origin + "/Sessions/Playing"):
            page.click("#watch")
        until(page, "document.querySelector('video').currentTime > 0.25")
        with page.expect_request(origin + "/Sessions/Playing/Progress"):
            page.click("#toggle")
        with page.expect_response(origin + "/Sessions/Logout"):
            page.click("#logout")
        assert not errors, errors
        assert events.index("/Sessions/Playing/Stopped") < events.index("/Sessions/Logout")
        assert stream_queries and reports[0][0] == "/Sessions/Playing"
        assert reports[-1][0] == "/Sessions/Playing/Stopped"
        assert sum(path.endswith("Stopped") for path, _ in reports) == 1
        assert any(body["IsPaused"] for path, body in reports if path.endswith("Progress"))
        assert reports[-1][1]["PositionTicks"] > 0
        for _, body in reports:
            assert body["ItemId"] == "film" and body["MediaSourceId"] == selected
            assert [body["PlaySessionId"]] == stream_queries[0]["PlaySessionId"]
        print("Browser library source, pause and ordered stop before logout passed")
    finally:
        page.close()
