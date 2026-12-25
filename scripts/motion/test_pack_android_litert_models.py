import hashlib
import json
import lzma
import tempfile
import unittest
from pathlib import Path

from pack_android_litert_models import ARTIFACT_REVISION, DICTIONARY_BYTES, pack_models


class AndroidLiteRtModelPackTest(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.source = self.root / "source"
        self.source.mkdir()
        self.output = self.root / "output"
        self.originals = {}
        self.manifest = {"format": 1, "license": "MIT", "models": {}}
        for model in ("anvil-s", "anvil-m"):
            providers = {}
            for provider, suffix in (("gpu", ""), ("npu", "-w8a8"), ("google-tensor-g6", "-google-tensor-g6")):
                name = f"{model}-720p{suffix}.tflite"
                data = (b"TFL3-shared-weights" * 4096) + name.encode()
                self.originals[name] = data
                (self.source / name).write_bytes(data)
                record = {
                    "file": name, "bytes": len(data),
                    "sha256": hashlib.sha256(data).hexdigest(),
                    "url": f"https://raw.githubusercontent.com/snapetech-org/pleazyng/{ARTIFACT_REVISION}/assets/motion_models/litert/{name}",
                }
                if provider == "google-tensor-g6":
                    record.update(backend="google-tensor", execution="aot", soc_model="Tensor_G6")
                providers[provider] = record
            self.manifest["models"][model] = {"variants": {"720p": providers}}
        self.write_manifest()

    def write_manifest(self):
        (self.source / "manifest.json").write_text(json.dumps(self.manifest))

    def test_every_model_round_trips_and_raw_files_are_not_staged(self):
        report = pack_models(self.source, self.output, {"arm64-v8a", "x86_64", "armeabi-v7a"})
        self.assertLess(report["packed_bytes"], report["raw_bytes"])
        self.assertEqual(set(report["packs"]), {"gpu", "npu", "google-tensor"})
        staged = json.loads((self.output / "manifest.json").read_text())
        self.assertFalse(list(self.output.glob("*.tflite")))
        for model in staged["models"].values():
            for record in model["variants"]["720p"].values():
                metadata = record["packed"]
                packed = (self.output / metadata["file"]).read_bytes()
                raw = lzma.decompress(packed, memlimit=17 * 1024**2)
                self.assertEqual(metadata["bytes"], len(packed))
                self.assertEqual(metadata["sha256"], hashlib.sha256(packed).hexdigest())
                self.assertEqual(metadata["unpacked_bytes"], len(raw))
                self.assertEqual(
                    raw[metadata["offset"]:metadata["offset"] + record["bytes"]],
                    self.originals[record["file"]],
                )

    def test_large_tensor_goes_first_and_all_manifest_slices_match(self):
        provider = "google-tensor-g6"
        record = self.manifest["models"]["anvil-s"]["variants"]["720p"][provider]
        data = self.originals[record["file"]] = b"X" * (DICTIONARY_BYTES + 1)
        record.update(bytes=len(data), sha256=hashlib.sha256(data).hexdigest())
        (self.source / record["file"]).write_bytes(data)
        self.write_manifest()
        pack_models(self.source, self.output, {"arm64-v8a"})
        result = json.loads((self.output / "manifest.json").read_text())
        decoded = lzma.decompress((self.output / "google-tensor.xz").read_bytes(), memlimit=17 * 1024**2)
        for model, expected in (("anvil-s", 0), ("anvil-m", len(data))):
            item = result["models"][model]["variants"]["720p"][provider]
            self.assertEqual(item["packed"]["offset"], expected)
            self.assertEqual(decoded[expected:expected + item["bytes"]], self.originals[item["file"]])

    def test_switching_to_armv7_removes_incompatible_and_stale_packs(self):
        pack_models(self.source, self.output, {"arm64-v8a"})
        report = pack_models(self.source, self.output, {"armeabi-v7a"})
        self.assertEqual(set(report["packs"]), {"gpu"})
        self.assertEqual({file.name for file in self.output.iterdir()}, {"manifest.json", "gpu.xz"})
        staged = json.loads((self.output / "manifest.json").read_text())
        for model in staged["models"].values():
            self.assertEqual(set(model["variants"]["720p"]), {"gpu"})

    def test_intel_keeps_generic_npu_and_fallback_but_no_tensor_pack(self):
        report = pack_models(self.source, self.output, {"x86_64"})
        self.assertEqual(set(report["packs"]), {"gpu", "npu"})

    def test_amazon_compatible_profile_bundles_npu_and_leaves_tensor_unbundled(self):
        report = pack_models(
            self.source,
            self.output,
            {"arm64-v8a", "armeabi-v7a"},
            exclude_bundled_groups={"google-tensor", "samsung"},
        )
        self.assertEqual(set(report["packs"]), {"gpu", "npu"})
        staged = json.loads((self.output / "manifest.json").read_text())
        for model in staged["models"].values():
            providers = model["variants"]["720p"]
            self.assertIn("packed", providers["npu"])
            self.assertNotIn("packed", providers["google-tensor-g6"])
            self.assertIn("url", providers["google-tensor-g6"])

    def test_unbundled_mode_is_explicit_pinned_and_cleans_previous_packs(self):
        pack_models(self.source, self.output, {"arm64-v8a"})
        report = pack_models(self.source, self.output, {"arm64-v8a"}, bundle=False)
        self.assertEqual(report["packed_bytes"], 0)
        self.assertEqual([path.name for path in self.output.iterdir()], ["manifest.json"])
        record = self.manifest["models"]["anvil-s"]["variants"]["720p"]["gpu"]
        record["url"] = "https://example.com/latest.tflite"
        self.write_manifest()
        with self.assertRaisesRegex(ValueError, "immutable"):
            pack_models(self.source, self.output, {"arm64-v8a"}, bundle=False)

    def test_hash_mismatch_preserves_previous_output(self):
        pack_models(self.source, self.output, {"arm64-v8a"})
        previous = (self.output / "manifest.json").read_bytes()
        name, original = next(iter(self.originals.items()))
        (self.source / name).write_bytes(original[:-1] + b"!")
        with self.assertRaisesRegex(ValueError, "SHA-256"):
            pack_models(self.source, self.output, {"arm64-v8a"})
        self.assertEqual((self.output / "manifest.json").read_bytes(), previous)

    def test_rejects_path_escape_symlink_unknown_provider_and_abi(self):
        record = self.manifest["models"]["anvil-s"]["variants"]["720p"]["gpu"]
        original = record["file"]
        record["file"] = "../escape.tflite"
        self.write_manifest()
        with self.assertRaisesRegex(ValueError, "Unsafe"):
            pack_models(self.source, self.output, {"arm64-v8a"})
        record["file"] = original
        self.write_manifest()
        target = self.source / original
        data = target.read_bytes()
        target.unlink()
        (self.root / "external.tflite").write_bytes(data)
        target.symlink_to(self.root / "external.tflite")
        with self.assertRaisesRegex(ValueError, "Missing"):
            pack_models(self.source, self.output, {"arm64-v8a"})
        target.unlink()
        target.write_bytes(data)
        self.manifest["models"]["anvil-s"]["variants"]["720p"]["new-provider"] = dict(record)
        self.write_manifest()
        with self.assertRaisesRegex(ValueError, "No ABI/pack policy"):
            pack_models(self.source, self.output, {"arm64-v8a"})
        with self.assertRaisesRegex(ValueError, "ABIs"):
            pack_models(self.source, self.output, {"mips"})

    def test_reproducible_output(self):
        pack_models(self.source, self.output, {"arm64-v8a"})
        before = {path.name: path.read_bytes() for path in self.output.iterdir()}
        pack_models(self.source, self.output, {"arm64-v8a"})
        self.assertEqual(before, {path.name: path.read_bytes() for path in self.output.iterdir()})


if __name__ == "__main__":
    unittest.main()
