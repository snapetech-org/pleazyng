# SPDX-License-Identifier: GPL-3.0-or-later
import copy
import http.client
import json
import tempfile
import threading
import unittest
from pathlib import Path

from scripts.qa import hardware


class Reports(unittest.TestCase):
    def setUp(self):
        catalog = hardware.HERE.parents[1] / "docs/product/capabilities.json"
        self.templates = dict(hardware.reports(json.loads(catalog.read_text(encoding="utf-8"))))
        self.base = self.templates["xboxSeriesX"]
        self.data = copy.deepcopy(self.base)
        self.data.update(model="X", firmware="test", build="test", distribution="direct", display="test")
        for case in self.data["cases"].values():
            case.update(status="pass", evidence="mock")

    def test_device_isolation_and_scope(self):
        self.assertEqual(hardware.validate(self.base, self.data), [])
        for platform in ["xboxSeriesS", "switch2", "freebsd", "ps5", "roku"]:
            with self.assertRaises(ValueError):
                hardware.validate(self.templates[platform], self.data)
        self.assertIn("watchTogether", self.templates["switch2"]["cases"])
        self.assertNotIn("modeTest", self.templates["switch2"]["cases"])

    def test_library_session_checks(self):
        def instructions(platform):
            return self.templates[platform]["cases"]["library"]["test"]

        self.assertIn("PlaySessionId", instructions("switch2"))
        for platform in ("browser", "vega", "roku", "harmonyos"):
            self.assertIn("one stop per started attempt", instructions(platform))
        for platform in ("xboxSeriesS", "xboxSeriesX"):
            self.assertIn("Delay the first response", instructions(platform))
        self.assertIn("one intact session value", instructions("ps5"))
        for platform in ("android", "ios", "linux", "windows", "macos"):
            self.assertIn("mixed-case HLS", instructions(platform))

    def test_encoder_release_scope_and_editions(self):
        catalog = json.loads((hardware.HERE.parents[1] / "docs/product/capabilities.json").read_text())
        for report in [*self.templates.values(), *dict(hardware.edition_reports(catalog, self.templates)).values()]:
            platform = report["platform"]
            case = report["cases"]["encoderRelease"]
            self.assertEqual(case["status"], "untested")
            if platform in ("xboxSeriesS", "xboxSeriesX"):
                self.assertIn("fresh sessions per converted pane", case["test"])
            elif platform == "ps5":
                self.assertIn("internal reopen", case["test"])
            elif platform == "switch2":
                self.assertIn("converted audio", case["test"])
            elif platform in ("browser", "vega", "roku", "harmonyos"):
                self.assertIn("before the first frame", case["test"])
            else:
                self.assertIn("rejected probe", case["test"])

    def test_encoder_observations(self):
        for platform in self.templates:
            with self.subTest(platform=platform):
                data = hardware.encoder_form(platform)
                with self.assertRaises(ValueError):
                    hardware.check_encoders(platform, data)
                full = "normalReleases" in data
                data.update(directReleases=0, failedReleases=1, wrongTargetReleases=0,
                            jobsBefore=3 if full else 2, jobsAfter=2 if full else 1,
                            otherBeforeMs=20, otherAfterMs=21)
                if full:
                    data.update(normalReleases=1, replacementBeforeMs=1, replacementAfterMs=2)
                if platform == "ps5":
                    data["reopenReleases"] = 0
                if platform == "switch2":
                    data["audioReleases"] = 1
                self.assertEqual(hardware.check_encoders(platform, data), [])
                for field in data:
                    bad = 100 if field.endswith("BeforeMs") else 0 if data[field] else 1
                    self.assertTrue(hardware.check_encoders(platform, {**data, field: bad}), field)

    def test_encoder_forms_reject_partial_or_identifying_input(self):
        form = hardware.encoder_form("linux")
        for bad in (None, {}, {**form, "url": "private"}, *({**form, "jobsBefore": value}
                    for value in (True, -1, 2.5, 2**53, "private"))):
            with self.assertRaises(ValueError) as error:
                hardware.check_encoders("linux", bad)
            self.assertNotIn("private", str(error.exception))

    def test_distribution_coverage(self):
        catalog = json.loads((hardware.HERE.parents[1] / "docs/product/capabilities.json").read_text())
        editions = dict(hardware.edition_reports(catalog, self.templates))
        self.assertEqual(len(editions), sum(len(v) for v in catalog["editions"].values()))
        self.assertNotIn("moonlight", editions["ios-appleStore"]["cases"])
        self.assertEqual(editions["ios-appleStore"]["coverage"]["moonlight"], "restricted")
        self.assertIn("moonlight", editions["ios-direct"]["cases"])
        data = copy.deepcopy(editions["xboxSeriesX-direct"])
        data.update(model="X", firmware="test", display="test", build="one")
        for case in data["cases"].values():
            case.update(status="pass", evidence="synthetic")
        matrix = hardware.edition_matrix(editions, [data])
        self.assertEqual(matrix["xboxSeriesX-direct"]["status"], "recorded")
        self.assertEqual(matrix["xboxSeriesS-direct"]["status"], "untested")
        data["cases"]["neural4k"]["status"] = "blocked"
        self.assertEqual(hardware.edition_matrix(editions, [data])["xboxSeriesX-direct"]["status"], "review")
        for bad in [[data, data], [dict(data, distribution="googlePlay")], [dict(data, coverage={})]]:
            with self.assertRaises(ValueError):
                hardware.edition_matrix(editions, bad)

    def test_source_paths_match_editions(self):
        for key in ("vega", "browser", "roku"):
            self.assertIn("fresh invitation", self.templates[key]["cases"]["gameLibrary"]["test"])
        for key in ("ps5", "switch2", "xboxSeriesX", "xboxSeriesS"):
            self.assertIn("Sunshine", self.templates[key]["cases"]["gameLibrary"]["test"])
        for key in ("vega", "roku", "harmonyos", "browser"):
            self.assertIn("Jellyfin or Emby", self.templates[key]["cases"]["unattendedDvr"]["test"])
            self.assertIn("/public.m3u", self.templates[key]["cases"]["independentLibraries"]["test"])
        for key in ("browser", "vega"):
            self.assertIn("/podcast.xml", self.templates[key]["cases"]["feedAutomation"]["test"])
            self.assertIn("/sync.srt", self.templates[key]["cases"]["captions"]["test"])
            self.assertIn("/sync.ass", self.templates[key]["cases"]["captions"]["test"])
            self.assertIn("/pages.cbz", self.templates[key]["cases"]["read"]["test"])
            self.assertIn("/live.ts", self.templates[key]["cases"]["localIptvRecording"]["test"])
            self.assertIn("manual rejoin", self.templates[key]["cases"]["watchTogether"]["test"])
        self.assertIn("periodic sync", self.templates["browser"]["cases"]["podcastBackground"]["test"])
        self.assertNotIn("podcastBackground", self.templates["vega"]["cases"])
        self.assertIn("tenBit", self.templates["switch2"]["cases"]["p7fel"]["test"])
        for key in ("xboxSeriesS", "xboxSeriesX"):
            self.assertIn("toneMapped", self.templates[key]["cases"]["sdrMapping"]["test"])
        for key in ("browser", "vega", "harmonyos", "roku", "switch2", "xboxSeriesS", "xboxSeriesX", "ps5"):
            case = self.templates[key]["cases"]["localIptvRecording"]["test"]
            self.assertIn("/sample.m3u8", case)
            self.assertIn("one minute ahead", case)
            self.assertIn("cancel", case.lower())
            for stream in ("window", "gap", "stall"):
                self.assertIn(f"/{stream}.m3u8", case)
        self.assertIn("cache eviction", self.templates["roku"]["cases"]["downloads"]["test"])
        self.assertIn("Roku OS 16+", self.templates["roku"]["cases"]["watchTogether"]["test"])
        self.assertIn("sync.ass", self.templates["harmonyos"]["cases"]["captions"]["test"])
        self.assertIn("/live.ts", self.templates["harmonyos"]["cases"]["localIptvRecording"]["test"])
        self.assertIn("/pulse.mp3", self.templates["harmonyos"]["cases"]["downloads"]["test"])
        self.assertIn("manual rejoin", self.templates["harmonyos"]["cases"]["watchTogether"]["test"])
        self.assertIn("/live.ts", self.templates["ps5"]["cases"]["localIptvRecording"]["test"])

    def test_missing_evidence_and_unsupported_cases(self):
        case = self.data["cases"]["p7fel"]
        for state in ["untested", "automatic"]:
            case["status"] = state
            with self.assertRaises(ValueError):
                hardware.validate(self.base, self.data)
        for state in ["blocked", "failed", "unsupported"]:
            case["status"] = state
            self.assertEqual(hardware.validate(self.base, self.data), ["p7fel=" + state])
        case.update(status="pass", evidence=" ")
        with self.assertRaises(ValueError):
            hardware.validate(self.base, self.data)
        del self.data["cases"]["p7fel"]
        with self.assertRaises(ValueError):
            hardware.validate(self.base, self.data)


class Counters(unittest.TestCase):
    def test_timed_reports(self):
        data = dict(schema=1, platform="xbox", error=0, intervals=360, breaks=0, observedMs=1800000,
                    fel4kMs=0, neural4kMs=0, grid4kMs=0, gridClock4kMs=1800000, dvClock4kMs=0)
        self.assertEqual(hardware.soak(data, "grid-clock"), [])
        self.assertTrue(hardware.soak(data, "fel"))
        self.assertTrue(hardware.soak(dict(data, error=1), "grid-clock"))
        self.assertTrue(hardware.soak(dict(data, gridClock4kMs=900000, breaks=1), "grid-clock"))
        for key, value in [("intervals", 42), ("platform", "switch2"), ("schema", True),
                           ("url", "private"), ("fel4kMs", 1800000)]:
            with self.assertRaises(ValueError):
                hardware.soak(dict(data, **{key: value}), "grid-clock")
        self.assertTrue(hardware.soak(data, "grid"))
        counted = dict(data, gridClock4kMs=0, grid4kMs=1800000)
        self.assertEqual(hardware.soak(counted, "grid"), [])
        self.assertTrue(hardware.soak(counted, "grid-clock"))
        data.update(platform="switch2", gridClock4kMs=0, grid4kMs=1800000)
        self.assertEqual(hardware.soak(data, "grid"), [])

    def test_ps5_playback_diagnostics(self):
        data = dict(schema=1, displayWidth=3840, displayHeight=2160, felReconstructed=43201, felBase=0,
                    source=dict(width=3840, height=2160, frames=43201, fel=43201, midpoints=43200,
                                corrections=43200, breaks=0, longestGapUs=41667, spanUs=1800000000,
                                sourceSpanUs=1800000000, cadenceWindows=360,
                                minMilliFps=24000, maxMilliFps=24000), gridOverlapMs=1800000, panes=[
            dict(pane=i, width=3840, height=2160, decoded=44640, submitted=44640, native=0,
                 directTextures=0, uhdSubmitted=44640, sourceBreaks=0, recovered=0, longestGapMs=45, spanMs=1859917,
                 sourceSpanMs=1859917, cadenceWindows=370, minMilliFps=24000, maxMilliFps=24000)
            for i in range(1, 5)])
        self.assertFalse(hardware.ps5_counters(data, "grid"))
        self.assertTrue(hardware.ps5_counters(data, "grid", 30))
        self.assertTrue(hardware.ps5_counters(dict(data, gridOverlapMs=1799999), "grid"))
        with self.assertRaises(ValueError):
            hardware.ps5_counters(dict(data, gridOverlapMs=1860000), "grid")
        for change in (dict(minMilliFps=20000, maxMilliFps=28000), dict(cadenceWindows=1),
                       dict(cadenceWindows=372), dict(minMilliFps=24001)):
            source = dict(data["source"], **change)
            self.assertTrue(hardware.ps5_counters(dict(data, source=source), "fel"))
            panes = [dict(data["panes"][0], **change), *data["panes"][1:]]
            self.assertTrue(hardware.ps5_counters(dict(data, panes=panes), "grid"))
        legacy_source = data["source"].copy()
        for key in ("minMilliFps", "maxMilliFps", "cadenceWindows"):
            del legacy_source[key]
        self.assertTrue(hardware.ps5_counters(dict(data, source=legacy_source), "fel"))
        for change in (dict(uhdSubmitted=44639), dict(sourceBreaks=1)):
            panes = [dict(data["panes"][0], **change), *data["panes"][1:]]
            self.assertTrue(hardware.ps5_counters(dict(data, panes=panes), "grid"))
        legacy = copy.deepcopy(data)
        del legacy["gridOverlapMs"]
        for pane in legacy["panes"]:
            del pane["uhdSubmitted"], pane["sourceBreaks"]
        self.assertTrue(hardware.ps5_counters(legacy, "grid"))
        self.assertFalse(hardware.ps5_counters(data, "fel"))
        # Aggregate counts may include previews or other titles.
        self.assertFalse(hardware.ps5_counters(dict(data, felBase=1), "fel"))
        self.assertTrue(hardware.ps5_counters(dict(data, source=None), "fel"))
        for field, value in (("frames", 50000), ("fel", 43200), ("breaks", 1), ("width", 1920),
                             ("spanUs", 1799999999), ("longestGapUs", 250001)):
            short = dict(data["source"], **{field: value})
            self.assertTrue(hardware.ps5_counters(dict(data, source=short), "fel"))
        self.assertTrue(hardware.ps5_counters(data, "neural"))
        data["anvil"] = dict(quality=2, width=3840, height=2160, graphWidth=3840, graphHeight=2160,
                             frames=43200, aborted=0, late=0, skipped=0, slowestUs=34000, totalUs=1200000000, budgetUs=1800000000)
        self.assertFalse(hardware.ps5_counters(data, "neural"))
        self.assertTrue(hardware.ps5_counters(data, "neural-fast"))
        self.assertTrue(hardware.ps5_counters(data, "neural", provider="gpu"))
        recovery = dict(data["anvil"], frames=43199, skipped=1, pixelRecovery=1, pixelRecoveryLate=0)
        issues = hardware.ps5_counters(dict(data, anvil=recovery), "neural")
        self.assertIn("aborted, skipped or late corrections", issues)
        self.assertNotIn("inconsistent neural and foreground counts", issues)
        for change in (dict(pixelRecovery=2), dict(pixelRecoveryLate=2)):
            with self.assertRaises(ValueError):
                hardware.ps5_counters(dict(data, anvil=dict(recovery, **change)), "neural")
        model = dict(data["anvil"], gpuApplied=43200, cpuApplied=0, unavailable=0)
        measured = dict(data, anvil=model)
        self.assertFalse(hardware.ps5_counters(measured, "neural", provider="gpu"))
        self.assertTrue(hardware.ps5_counters(measured, "neural", provider="cpu"))
        model.update(cpuApplied=1, gpuApplied=43199)
        self.assertFalse(hardware.ps5_counters(measured, "neural"))
        self.assertTrue(hardware.ps5_counters(measured, "neural", provider="gpu"))
        model.update(cpuApplied=43200, gpuApplied=0)
        self.assertFalse(hardware.ps5_counters(measured, "neural", provider="cpu"))
        pixel = dict(data, pixel=dict(model, quality=5))
        del pixel["anvil"]
        self.assertFalse(hardware.ps5_counters(pixel, "neural-pixel", provider="cpu"))
        self.assertTrue(hardware.ps5_counters(pixel, "neural"))
        self.assertTrue(hardware.ps5_counters(measured, "neural-pixel"))
        for change in (dict(quality=1), dict(graphWidth=240), dict(late=1), dict(cpuApplied=0, gpuApplied=43200)):
            self.assertTrue(hardware.ps5_counters(dict(pixel, pixel=dict(pixel["pixel"], **change)), "neural-pixel"))
        model.update(unavailable=1)
        self.assertTrue(hardware.ps5_counters(measured, "neural"))
        model.update(cpuApplied=43199)
        with self.assertRaises(ValueError):
            hardware.ps5_counters(measured, "neural")
        del model["cpuApplied"]
        with self.assertRaises(ValueError):
            hardware.ps5_counters(measured, "neural")
        with self.assertRaises(ValueError):
            hardware.ps5_counters(data, "fel", provider="gpu")
        for width, height in ((240, 144), (128, 80), (64, 48)):
            fast = dict(data, anvil=dict(data["anvil"], quality=4, graphWidth=width, graphHeight=height))
            self.assertFalse(hardware.ps5_counters(fast, "neural-fast"))
            self.assertTrue(hardware.ps5_counters(fast, "neural"))
        for change in (dict(late=1), dict(quality=2), dict(graphHeight=80), dict(skipped=3)):
            self.assertTrue(hardware.ps5_counters(dict(fast, anvil=dict(fast["anvil"], **change)), "neural-fast"))
        self.assertTrue(hardware.ps5_counters(dict(data, anvil=dict(data["anvil"], quality=4)), "neural"))
        data["anvil"].update(graphWidth=1920, aborted=1, slowestUs=47000)
        self.assertEqual(len(hardware.ps5_counters(data, "neural")), 4)
        data["panes"][0].update(longestGapMs=320, submitted=44000, uhdSubmitted=44000)
        self.assertEqual(len(hardware.ps5_counters(data, "grid")), 3)
        data["panes"][2]["pane"] = 2
        with self.assertRaises(ValueError):
            hardware.ps5_counters(data, "grid")

    def test_single_player_throughput(self):
        timing = dict(schema=1, session=12345, minMilliFps=24000, maxMilliFps=24000,
                      hevc4kMs=0, sampledPictures=[43200, 0, 0, 0], pictureStalls=[0]*4,
                      platform="xbox", error=0, intervals=360, breaks=0, observedMs=1800000,
                      fel4kMs=1800000, neural4kMs=0, grid4kMs=0, gridClock4kMs=0, dvClock4kMs=0)
        stats = dict(schema=1, session=12345, platform="xbox", error=0, width=3840, height=2160, profile=7, sourceFrames=43200,
                     fel=43200, rpuOnly=0, midpoints=0, d3d11va=43200, gpu=43200, overBudget=0,
                     toneMapped=43200, peakUs=35000)
        flags = ["toneMapped", "gpu", "d3d11va"]
        self.assertFalse(hardware.check_single(stats, timing, "fel", 24, flags))
        self.assertTrue(hardware.check_single(stats, dict(timing, session=67890), "fel"))
        self.assertTrue(hardware.check_single(stats, dict(timing, minMilliFps=23000), "fel"))
        legacy = stats.copy()
        del legacy["session"]
        self.assertTrue(hardware.check_single(legacy, timing, "fel"))
        for invalid in (True, 0, 2**53, "12345"):
            with self.assertRaises(ValueError):
                hardware.check_single(dict(stats, session=invalid), timing, "fel")
        for key, value in [("width", 1920), ("toneMapped", 1), ("gpu", 43201), ("profile", 8),
                           ("peakUs", 42100), ("overBudget", 1), ("fel", 43199)]:
            self.assertTrue(hardware.check_single(dict(stats, **{key: value}), timing, "fel", 24, flags))
        self.assertTrue(hardware.check_single(stats, dict(timing, breaks=1), "fel"))
        self.assertTrue(hardware.check_single(stats, timing, "fel", 30))
        self.assertTrue(hardware.check_single(stats, timing, "fel", 20))
        self.assertTrue(hardware.check_single(stats, timing, "neural"))
        with self.assertRaises(ValueError):
            hardware.check_single(stats, timing, "fel", float("nan"))
        with self.assertRaises(ValueError):
            hardware.check_single(stats, dict(timing, platform="switch2"), "fel")

    def test_switch_continuous_routes(self):
        timing = dict(schema=1, session=12345, minMilliFps=24000, maxMilliFps=24000,
                      hevc4kMs=0, sampledPictures=[43157, 0, 0, 0], pictureStalls=[0]*4,
                      platform="switch2", error=0, intervals=360, breaks=0, observedMs=1800000,
                      fel4kMs=1800000, neural4kMs=0, grid4kMs=0, gridClock4kMs=0, dvClock4kMs=0)
        stats = dict(schema=1, session=12345, platform="switch2", error=0, decoded=43161, shown=43157, dropped=0,
                     fel=43157, rpuOnly=0, midpoints=0, midpointMisses=0, seeks=0, rebuffers=0,
                     serverConverted=0, elapsedMs=1805000, tenBit=43157)
        self.assertFalse(hardware.check_single(stats, timing, "fel", 24000/1001, ["tenBit"]))
        self.assertTrue(hardware.check_single(dict(stats, tenBit=1), timing, "fel", 24000/1001, ["tenBit"]))
        routed = dict(stats, hevcHardware=0, hevcSoftware=43157, displayQueried=1, hdrFormats=3, toneMapped=0)
        self.assertFalse(hardware.check_single(routed, timing, "fel", 24000/1001, ["hevcSoftware"]))
        self.assertTrue(hardware.check_single(routed, timing, "fel", 24000/1001, ["hevcHardware"]))
        stats.update(fel=0, tenBit=0, midpoints=42000)
        timing.update(fel4kMs=0, neural4kMs=1800000)
        self.assertFalse(hardware.check_single(stats, timing, "neural", 24000/1001))
        for key, value in [("midpoints", 1), ("seeks", 1), ("elapsedMs", 20000), ("midpointMisses", 2)]:
            self.assertTrue(hardware.check_single(dict(stats, **{key: value}), timing, "neural", 24000/1001))

    def test_switch_hevc_continuity(self):
        timing = dict(schema=1, session=44, minMilliFps=24000, maxMilliFps=24000, platform="switch2",
                      error=0, intervals=360, breaks=0, observedMs=1800000, hevc4kMs=1800000,
                      fel4kMs=0, neural4kMs=0, grid4kMs=0, gridClock4kMs=0, dvClock4kMs=0,
                      sampledPictures=[43200, 0, 0, 0], pictureStalls=[0]*4)
        stats = dict(schema=1, session=44, platform="switch2", error=0, decoded=43204, shown=43201,
                     dropped=0, fel=0, rpuOnly=0, midpoints=0, midpointMisses=0, seeks=0, rebuffers=0,
                     serverConverted=0, elapsedMs=1800010, hevcHardware=43201, hevcSoftware=0,
                     displayQueried=1, hdrFormats=3, toneMapped=0)
        def review(t=timing, s=stats):
            return hardware.check_single(s, t, "hevc", 24, ["hevcHardware"])
        self.assertFalse(review())
        self.assertTrue(review(s=dict(stats, hevcHardware=43200, hevcSoftware=1)))
        self.assertTrue(review(dict(timing, pictureStalls=[1, 0, 0, 0])))
        self.assertTrue(review(dict(timing, sampledPictures=[43190, 0, 0, 0])))
        self.assertTrue(review(dict(timing, sampledPictures=[43200, 1, 0, 0])))
        for bad in ([True, 0, 0, 0], [0], [43201, 0, 0, 0], [-1, 0, 0, 0]):
            with self.assertRaises(ValueError):
                review(dict(timing, pictureStalls=bad))
        for keys in ([], ["hevcHardware", "hevcSoftware"]):
            with self.assertRaises(ValueError):
                hardware.check_single(stats, timing, "hevc", 24, keys)
        pq = dict(stats, hevcHardware=0, hevcSoftware=43201, baseTenBit=43201,
                  hdrSwaps=43201, hdrSwapFailures=0, nativeHdr=43200, hdrFallbacks=0,
                  toneMapped=1, unmappedTenBit=0)
        self.assertFalse(hardware.check_single(pq, timing, "hevc", 24,
                                               ["hevcSoftware", "nativeHdr", "baseTenBit"]))
        legacy = {k: v for k, v in timing.items() if k not in ("sampledPictures", "pictureStalls", "hevc4kMs")}
        self.assertTrue(review(legacy))

    def test_four_independent_panes(self):
        timing = dict(schema=1, session=12345, minMilliFps=24000, maxMilliFps=24000,
                      hevc4kMs=0, sampledPictures=[43200]*4, pictureStalls=[0]*4,
                      platform="xbox", error=0, intervals=360, breaks=0, observedMs=1800000,
                      fel4kMs=0, neural4kMs=0, grid4kMs=1800000, gridClock4kMs=0, dvClock4kMs=0)
        stats = dict(width=3840, height=2160, profile=0, sourceFrames=43200, fel=0, rpuOnly=0,
                     midpoints=0, d3d11va=43200, gpu=0, overBudget=0, peakUs=30000)
        xbox = dict(schema=1, session=12345, platform="xbox", panes=[
            dict(route="embedded", decoder=stats.copy(), softwareRetry=False) for _ in range(4)])
        self.assertEqual(hardware.check_grid(xbox, timing), [])
        self.assertTrue(hardware.check_grid(xbox, dict(timing, session=67890)))
        self.assertTrue(hardware.check_grid(xbox, dict(timing, minMilliFps=22000, maxMilliFps=26000)))
        with self.assertRaises(ValueError):
            hardware.check_grid(xbox, dict(timing, minMilliFps=25000))
        self.assertTrue(hardware.check_grid(xbox, timing, 30))
        self.assertTrue(hardware.check_grid(xbox, timing, 20))
        self.assertTrue(hardware.check_grid(xbox, dict(timing, breaks=1)))
        self.assertTrue(hardware.check_grid(xbox, dict(timing, grid4kMs=1799999)))
        self.assertEqual(hardware.check_grid(xbox, timing, require=["d3d11va"]), [])
        self.assertTrue(hardware.check_grid(xbox, timing, require=["gpu"]))
        self.assertTrue(hardware.check_grid(xbox, timing, require=["fel"]))
        for key, value in [("peakUs", 0), ("peakUs", 43000), ("gpu", 43201), ("d3d11va", 43199),
                           ("sourceFrames", 60000)]:
            xbox["panes"][2]["decoder"] = dict(stats, **{key: value})
            self.assertTrue(hardware.check_grid(xbox, timing, require=["d3d11va"]))
        xbox["panes"][2]["decoder"] = stats.copy()
        xbox["panes"][1]["softwareRetry"] = True
        self.assertIn("pane 2 retried in software", hardware.check_grid(xbox, timing))
        xbox["panes"][1]["softwareRetry"] = False
        xbox["panes"][1]["route"] = "system"
        self.assertIn("pane 2 ended on system", hardware.check_grid(xbox, timing))
        xbox["panes"][1]["decoder"]["url"] = "invalid"
        with self.assertRaises(ValueError):
            hardware.check_grid(xbox, timing)
        switch = dict(schema=1, session=12345, platform="switch2", audioPane=3, panes=[
            dict(index=i, width=3840, height=2160, decoded=43205, shown=43200, dropped=0,
                 fel=0, rpuOnly=0, midpoints=0, midpointMisses=0) for i in range(4)])
        with self.assertRaises(ValueError):
            hardware.check_grid(switch, timing)
        timing["platform"] = "switch2"
        self.assertEqual(hardware.check_grid(switch, timing), [])
        # The writer can list panes in a different order than the sampler.
        reordered = dict(switch, panes=list(reversed(switch["panes"])))
        self.assertTrue(hardware.check_grid(reordered, dict(timing, sampledPictures=[43200,43180,43200,43200])))
        gaps = hardware.check_grid(reordered, dict(timing, pictureStalls=[0,1,0,0]))
        self.assertEqual(len(gaps), 1)
        self.assertIn("pane 2 source picture gap", gaps[0])
        self.assertTrue(hardware.check_grid(switch, timing, require=["d3d11va"]))
        requirements = ["hevcSoftware", "nativeHdr", "baseTenBit"]
        self.assertTrue(hardware.check_grid(switch, timing, require=requirements))
        measured = dict(switch, hdrSwaps=43201, hdrSwapFailures=0, hdrGridSwaps=43198,
                        hdrGridLongestGapMs=42, panes=[
            dict(p, hevcHardware=0, hevcSoftware=43200, nativeHdr=43199, hdrFallbacks=0,
                 tenBit=0, baseTenBit=43200, toneMapped=1, unmappedTenBit=0) for p in switch["panes"]])
        self.assertEqual(hardware.check_grid(measured, timing, require=requirements), [])
        legacy = {k: v for k, v in measured.items() if not k.startswith("hdrGrid")}
        self.assertEqual(hardware.check_grid(legacy, timing), [])
        self.assertIn("missing four-pane HDR swap measurements",
                      hardware.check_grid(legacy, timing, require=requirements))
        for changes in (dict(hdrGridSwaps=43197), dict(hdrGridLongestGapMs=251), dict(hdrGridLongestGapMs=0)):
            self.assertTrue(hardware.check_grid(dict(measured, **changes), timing, require=requirements))
        self.assertEqual(hardware.check_grid(dict(measured, hdrGridLongestGapMs=250), timing,
                                             require=requirements), [])
        for changes in (dict(hdrGridSwaps=43202), dict(hdrGridSwaps=True), dict(hdrGridLongestGapMs=-1)):
            with self.assertRaises(ValueError):
                hardware.check_grid(dict(measured, **changes), timing)
        with self.assertRaises(ValueError):
            hardware.check_grid(dict(legacy, hdrGridSwaps=43200), timing)
        for changes in (dict(hdrSwaps=43198), dict(hdrSwapFailures=1)):
            self.assertTrue(hardware.check_grid(dict(measured, **changes), timing, require=requirements))
        with self.assertRaises(ValueError):
            impossible = [dict(p, hevcHardware=43200, hevcSoftware=0) for p in measured["panes"]]
            hardware.check_grid(dict(measured, panes=impossible), timing)
        for change in (dict(hevcSoftware=43199), dict(hdrFallbacks=1)):
            bad = [dict(p, **change) if p["index"] == 2 else p for p in measured["panes"]]
            issues = hardware.check_grid(dict(measured, panes=bad), timing, require=requirements)
            self.assertEqual(len(issues), 1)
            self.assertTrue(issues[0].startswith("pane 3 "))
        del measured["panes"][0]["nativeHdr"]
        with self.assertRaises(ValueError):
            hardware.check_grid(measured, timing)
        # Staggered pane starts do not make the last pane's cadence invalid.
        switch["panes"][0].update(decoded=44400, shown=44400)
        self.assertFalse(hardware.check_grid(switch, timing))
        switch["panes"][2]["dropped"] = 1
        self.assertIn("pane 3 dropped", hardware.check_grid(switch, timing))
        switch["panes"][2]["index"] = 0
        with self.assertRaises(ValueError):
            hardware.check_grid(switch, timing)

    def test_mixed_layers_and_fallback(self):
        xbox = dict(schema=1, platform="xbox", width=3840, height=2160, profile=7,
                    sourceFrames=100, fel=100, rpuOnly=0, gpu=100, d3d11va=100,
                    midpoints=0, overBudget=0, peakUs=25123, error=0)
        self.assertEqual(hardware.counters(xbox, ["fel", "gpu", "d3d11va"]), [])
        self.assertFalse(hardware.counters(dict(xbox, toneMapped=100), ["fel", "toneMapped"]))
        self.assertTrue(hardware.counters(xbox, ["toneMapped"]))
        self.assertTrue(hardware.counters(dict(xbox, toneMapped=97), ["toneMapped"]))
        with self.assertRaises(ValueError):
            hardware.counters(dict(xbox, toneMapped=101), [])
        xbox.update(fel=4, gpu=0, error=1, overBudget=9)
        issues = hardware.counters(xbox, ["fel", "gpu"])
        self.assertIn("gpu absent", issues)
        self.assertIn("overBudget", issues)
        self.assertIn("error", issues)
        self.assertTrue(any("4 of 100" in message for message in issues))
        with self.assertRaises(ValueError):
            hardware.counters(dict(xbox, url="private"), [])
        with self.assertRaises(ValueError):
            hardware.counters(dict(xbox, fel=-1), [])

    def test_presentation_counts(self):
        switch = dict(platform="switch2", schema=1, decoded=160, shown=157, dropped=0,
                      fel=0, rpuOnly=157, midpoints=0, midpointMisses=0, seeks=1,
                      rebuffers=0, serverConverted=0, elapsedMs=6500, error=0)
        self.assertEqual(hardware.counters(switch, ["rpuOnly"]), [])
        self.assertEqual(hardware.counters(switch, ["tenBit"]), ["tenBit absent"])
        base = dict(switch, rpuOnly=0, baseTenBit=157, tenBit=0)
        self.assertFalse(hardware.counters(base, ["baseTenBit"]))
        route = dict(base, hevcHardware=0, hevcSoftware=157, toneMapped=157, displayQueried=1, hdrFormats=3)
        self.assertFalse(hardware.counters(route, ["hevcSoftware", "toneMapped", "baseTenBit"]))
        self.assertEqual(hardware.counters(route, ["hevcHardware"]), ["hevcHardware absent"])
        self.assertFalse(hardware.counters(dict(route, displayQueried=0, hdrFormats=0), []))
        for key, value in (("hevcHardware", 1), ("toneMapped", 156), ("displayQueried", 0),
                           ("displayQueried", 2), ("hdrFormats", 4)):
            with self.assertRaises(ValueError):
                hardware.counters(dict(route, **{key: value}), [])
        native = dict(route, nativeHdr=156, hdrSwaps=390, hdrSwapFailures=0,
                      toneMapped=1, unmappedTenBit=0, hdrFallbacks=0)
        self.assertFalse(hardware.counters(native, ["nativeHdr", "baseTenBit"]))
        self.assertFalse(hardware.counters(dict(native, toneMapped=0, unmappedTenBit=1), ["nativeHdr"]))
        self.assertTrue(hardware.counters(native, ["toneMapped"]))
        self.assertTrue(hardware.counters(route, ["nativeHdr"]))
        for changes in (dict(hdrSwapFailures=1), dict(hdrSwaps=155), dict(hdrFallbacks=1),
                        dict(nativeHdr=154, toneMapped=3), dict(nativeHdr=0, toneMapped=157)):
            self.assertTrue(hardware.counters(dict(native, **changes), ["nativeHdr"]))
        short = dict(native, nativeHdr=29, shown=30, hevcSoftware=30, baseTenBit=30)
        self.assertTrue(hardware.counters(short, ["nativeHdr"]))
        for changes in (dict(toneMapped=2), dict(unmappedTenBit=1), dict(hdrFallbacks=2),
                        dict(nativeHdr=True), dict(hdrSwaps=-1)):
            with self.assertRaises(ValueError):
                hardware.counters(dict(native, **changes), [])
        del native["hdrSwaps"]
        with self.assertRaises(ValueError):
            hardware.counters(native, [])
        del route["hevcHardware"]
        with self.assertRaises(ValueError):
            hardware.counters(route, [])
        self.assertTrue(hardware.counters(base, ["tenBit"]))
        self.assertTrue(hardware.counters(dict(base, baseTenBit=156), ["baseTenBit"]))
        with self.assertRaises(ValueError):
            hardware.counters(dict(base, fel=1), [])
        self.assertFalse(hardware.counters(dict(switch, tenBit=157), ["tenBit"]))
        self.assertTrue(hardware.counters(dict(switch, tenBit=156), ["tenBit"]))
        with self.assertRaises(ValueError):
            hardware.counters(dict(switch, tenBit=157, rpuOnly=156), [])
        self.assertEqual(hardware.counters(switch, ["fel"]), ["fel absent"])
        with self.assertRaises(ValueError):
            hardware.counters(dict(switch, dropped=17), [])


class Fixtures(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        (self.root / "media").mkdir()
        self.file = self.root / "media" / "sync.mp4"
        self.file.write_bytes(b"0123456789")
        self.manifest = {"media": {"sync.mp4": hardware.digest(self.file)}}

    def test_seek_and_path_boundary(self):
        with hardware.serve_files(self.root, self.manifest, "127.0.0.1", 0) as server:
            thread = threading.Thread(target=server.serve_forever, daemon=True)
            thread.start()
            try:
                def request(path, region=None, method="GET"):
                    client = http.client.HTTPConnection("127.0.0.1", server.server_port, timeout=5)
                    try:
                        client.request(method, path, headers={"Range": region} if region else {})
                        response = client.getresponse()
                        return response.status, response.read(), response.getheader("Content-Range")
                    finally:
                        client.close()

                self.assertEqual(request("/sync.mp4", method="HEAD"), (200, b"", None))
                self.assertEqual(request("/sync.mp4?angle=2", "bytes=3-5"), (206, b"345", "bytes 3-5/10"))
                self.assertEqual(request("/sync.mp4", "bytes=-2")[1], b"89")
                self.assertEqual(request("/sync.mp4", "bytes=6-")[1], b"6789")
                for region in ["bytes=-0", "bytes=10-", "bytes=8-2", "bytes=1-2,4-5"]:
                    self.assertEqual(request("/sync.mp4", region)[0], 416)
                for path in ["/", "/../manifest.json", "/reports/linux.json", "/%2e%2e/hardware.py"]:
                    self.assertEqual(request(path)[0], 404)
            finally:
                server.shutdown()
                thread.join()

    def test_live_windows_gaps_and_independent_slots(self):
        fixtures = hardware.RecordingFixtures()
        def window(now, name="window", body=True):
            return fixtures.playlist(f"/{name}.m3u8", body, now).decode().splitlines()

        window(0, body=False)
        self.assertEqual(fixtures.started, {})
        first = window(4)
        self.assertEqual(first[5::2], ["sample0.ts", "sample1.ts", "sample2.ts"])
        self.assertEqual(window(5), first)
        self.assertEqual(window(6)[5::2], ["sample1.ts", "sample2.ts", "sample3.ts"])
        self.assertEqual(window(6, "window-8"), first)
        last = window(10)
        self.assertIn("#EXT-X-MEDIA-SEQUENCE:3", last)
        self.assertEqual(last[-1], "#EXT-X-ENDLIST")
        self.assertEqual(window(19), first)
        self.assertEqual(window(0, "gap"), first)
        self.assertIn("#EXT-X-MEDIA-SEQUENCE:4", window(2, "gap"))
        self.assertIn("delayed.ts", window(0, "stall"))
        self.assertIsNone(fixtures.playlist("/window-9.m3u8", True, 0))

    def test_recording_server_segment_size_and_cache_controls(self):
        from unittest.mock import patch
        for name in ["pulse.mp3"] + [f"sample{i}.ts" for i in range(6)]:
            file = self.root / "media" / name
            file.write_bytes(b"x" * 9000)
            self.manifest["media"][name] = hardware.digest(file)
        with hardware.serve_files(self.root, self.manifest, "127.0.0.1", 0, origin="https://lab.example") as server:
            thread = threading.Thread(target=server.serve_forever, daemon=True)
            thread.start()
            try:
                with patch.object(hardware.time, "sleep") as pause:
                    for method, path in [("GET", "/stall.m3u8"), ("HEAD", "/delayed.ts"), ("GET", "/delayed.ts")]:
                        client = http.client.HTTPConnection("127.0.0.1", server.server_port, timeout=5)
                        try:
                            client.request(method, path)
                            reply = client.getresponse()
                            self.assertEqual(reply.status, 200)
                            self.assertEqual(reply.getheader("Cache-Control"), "no-store")
                            self.assertEqual(reply.getheader("Access-Control-Allow-Origin"), "*")
                            content = reply.read()
                            if path.endswith(".ts"):
                                self.assertEqual(reply.getheader("Content-Length"), "9000")
                                self.assertEqual(content, b"" if method == "HEAD" else b"x" * 9000)
                            else:
                                self.assertIn(b"delayed.ts", content)
                        finally:
                            client.close()
                    pause.assert_called_once_with(6)
            finally:
                server.shutdown()
                thread.join()

    def test_absolute_sources(self):
        paths = {"/pulse.mp3": self.file}
        sources = hardware.public_lists("https://lab.example:8068", paths)
        self.assertIn(b"https://lab.example:8068/sync.mp4", sources["/public.m3u"][1])
        self.assertEqual(sources["/atom.xml"][0], "application/atom+xml")
        self.assertIn(b'rel="enclosure" href="https://lab.example:8068/pulse.mp3"', sources["/atom.xml"][1])
        self.assertIn(b'https://lab.example:8068/pulse.mp3" type="audio/mpeg" length="10"', sources["/podcast.xml"][1])
        for origin in ["http://lab", "https://lab/extra", "https://user@lab", "https://lab:99999", "https://lab?a=b"]:
            with self.assertRaises(ValueError):
                hardware.public_lists(origin, paths)

    def test_tampering(self):
        self.file.write_bytes(b"other")
        with self.assertRaises(ValueError):
            hardware.serve_files(self.root, self.manifest, "127.0.0.1", 0)
        self.file.unlink()
        (self.root / "private").write_bytes(b"0123456789")
        self.file.symlink_to(self.root / "private")
        with self.assertRaises(ValueError):
            hardware.serve_files(self.root, self.manifest, "127.0.0.1", 0)


if __name__ == "__main__":
    unittest.main()
