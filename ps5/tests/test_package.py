from pathlib import Path
import hashlib
import io
import json
import subprocess
import sys
import tempfile
import unittest
import zipfile
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import prepare
import integrate
import release
import tv


class Package(unittest.TestCase):
    def test_player_headers_include_all_native_and_generated_headers(self):
        with tempfile.TemporaryDirectory() as tmp:
            tree = Path(tmp)
            include = tree / "projects/evoplayer/include/pleazyng"
            include.mkdir(parents=True)
            names = {p.name for p in (release.HERE / "native").iterdir() if p.suffix in {".h", ".hpp"}}
            self.assertIn("pane_decoder.h", names)
            self.assertIn("private_gateway.hpp", names)
            names.update({"anvil_graph.hpp", "tv_tokens.hpp", "tabs.hpp", "future.h"})
            for name in names | {"unrelated.o", ".env"}:
                (include / name).write_text("fixture")
            self.assertEqual(set(release.player_headers(tree)), {
                f"projects/evoplayer/include/pleazyng/{name}" for name in names
            })
            (include / "link.h").symlink_to("unrelated.o")
            with self.assertRaises(ValueError):
                list(release.player_headers(tree))

    def test_tv_layout_does_not_take_focus_inset(self):
        sample = "class NgFocusStyle { this.cardGap = 0, } class NgTokens { const NgTokens({this.cardGap = 12,}); }"
        self.assertEqual(tv.extract_constructor(sample), "this.cardGap = 12,")
        with tempfile.TemporaryDirectory() as tmp:
            out = Path(tmp) / "tv_tokens.hpp"
            tv.generate(out)
            generated = out.read_text()
            self.assertNotIn("cardGap=0.0f", generated)
            self.assertIn("posterScales[]={0.82f,0.91f,1.0f,1.1f,1.2f};", generated)

    def test_tv_tabs_follow_flat_rail_order(self):
        with tempfile.TemporaryDirectory() as tmp:
            out = Path(tmp) / "tabs.hpp"
            integrate.tabs(out)
            routes = json.loads("[" + out.read_text().split("[]={", 1)[1].split("}", 1)[0] + "]")
            self.assertEqual(routes, [
                "profile", "search", "discover", "libraries", "music", "liveTv", "explore",
                "find-next", "saved-picks", "requests", "connectors", "games", "downloads",
                "multiview", "settings",
            ])

    def test_report_privacy(self):
        script = r"""
const assert = require("node:assert/strict");
const ISSUES = "https://github.com/snapetech-org/pleazyng/issues/new";
const INFO = { version: "v3.0.62", model: "private", build: "secret" };
const $ = id => ({ value: "  Audio & video\nout of sync  " });
let REPORT_KIND = "play";
""" + prepare.REPORT_URL + r"""
const url = new URL(reportURL());
assert.equal(url.origin + url.pathname, ISSUES);
assert.deepEqual([...url.searchParams], [["title", "[PS5] Playback"],
    ["body", "Pleazyng 3.0.62\n\nAudio & video\nout of sync"]]);
INFO.version = "3.0.62?token=secret";
REPORT_KIND = "bug";
assert.deepEqual([...new URL(reportURL()).searchParams], [["title", "[PS5] App"],
    ["body", "Audio & video\nout of sync"]]);
"""
        subprocess.run(["node", "-e", script], check=True)

    def test_version(self):
        self.assertEqual(prepare.content_version("3.0.62"), "03.000.062")
        self.assertLess(prepare.content_version("3.0.99"), prepare.content_version("3.0.100"))
        for bad in ["100.0.0", "1.1000.1", "2.1.1000", "v1.0.0", "2.0.1+3", "3.1", "0.1.03"]:
            with self.assertRaises(ValueError):
                prepare.content_version(bad)

    def test_identity(self):
        result = prepare.identity({"titleId": "PPSA99039", "applicationDrmType": "free",
                                   "localizedParameters": {"defaultLanguage": "en-US", "en-US": {}}}, "3.0.62")
        self.assertEqual(result["titleId"], prepare.TITLE)
        self.assertRegex(result["contentId"], r"^UP9000-PPSA\d{5}_00-[A-Z0-9]{16}$")
        self.assertEqual(result["localizedParameters"]["en-US"]["titleName"], "Pleazyng")
        with self.assertRaises(ValueError):
            prepare.identity(result, "3.0.62")

    def test_shader_pair_and_model_binding(self):
        model_data = {"anvil-s.bin": b"model-s", "anvil-m.bin": b"model-m"}
        model_hashes = {"s": hashlib.sha256(model_data["anvil-s.bin"]).hexdigest(),
                        "m": hashlib.sha256(model_data["anvil-m.bin"]).hexdigest()}
        assets = {"assets/pleazyng/anvil.sb": b"shader", "assets/pleazyng/anvil.reflection": b"reflection"}
        assets.update({"assets/pleazyng/" + name: data for name, data in model_data.items()})
        hashes = {"anvil.sb": hashlib.sha256(b"shader").hexdigest(),
                  "anvil.reflection": hashlib.sha256(b"reflection").hexdigest()}
        hashes.update({f"anvil-{key}.bin": model_hashes[key] for key in ("s", "m")})
        assets["assets/pleazyng/anvil.sha256"] = "".join(
            f"{digest}  {name}\n" for name, digest in hashes.items()).encode()
        with patch.dict(release.LOCK["anvil"]["packed_sha256"], model_hashes):
            self.assertEqual(release.verify_gpu(assets.__getitem__), hashes)
            for name in assets:
                with self.subTest(name=name), self.assertRaises(ValueError):
                    release.verify_gpu({**assets, name: assets[name] + b"!"}.__getitem__)

    def test_invalid_archives(self):
        for file in ["../loose", "other-title/eboot.bin", "sce_sys/icon0.png", "evo-pkg-install"]:
            buf = io.BytesIO()
            with zipfile.ZipFile(buf, "w") as archive:
                archive.writestr(prepare.TITLE + "/" + file, b"")
            with self.assertRaises(ValueError):
                release.verify_folder(buf, "3.0.62")

    def test_release_tampering(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            for name in (release.SOURCE, release.IMAGE, release.FOLDER):
                (root / name).write_bytes(b"old")
            record = {"version": "3.0.62", "commit": "b" * 40, "components": prepare.LOCK,
                      "sha256": {p.name: release.digest(p) for p in root.iterdir()}}
            (root / release.PROVENANCE).write_text(json.dumps(record))
            (root / release.IMAGE).write_bytes(b"changed")
            with self.assertRaisesRegex(ValueError, "checksum"):
                release.verify(root, record["version"], record["commit"])
            with self.assertRaisesRegex(ValueError, "provenance"):
                release.verify(root, record["version"], "f" * 40)
            (root / release.FOLDER).unlink()
            with self.assertRaisesRegex(ValueError, "asset set"):
                release.verify(root, record["version"], record["commit"])
