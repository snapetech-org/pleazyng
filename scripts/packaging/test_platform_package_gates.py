"""Exercise final-package gates without pretending to compile native SDK code."""
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest
from unittest.mock import patch
import zipfile

ROOT = Path(__file__).resolve().parents[2]


def load(name, relative):
    spec = importlib.util.spec_from_file_location(name, ROOT / relative)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


roku = load("pleazyng_roku_packager", "roku/package.py")
harmony = load("pleazyng_harmony_packager", "harmonyos/build.py")


class PlatformPackageGateTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)

    def roku_source(self):
        source = self.root / "roku"
        for directory in ("components", "source", "images"):
            (source / directory).mkdir(parents=True)
        (self.root / "pubspec.yaml").write_text("version: 3.0.59+218\n")
        (source / "manifest").write_text(
            "title=Pleazyng\nmajor_version=0\nminor_version=1\nbuild_version=0\n"
        )
        shutil.copyfile(ROOT / "roku/THIRD_PARTY_NOTICES.md", source / "THIRD_PARTY_NOTICES.md")
        (source / "source/config.brs").write_text(
            'function RokuBillingOrigin() as string\n'
            'return "https://billing.pleazyng.app"\nend function\n'
            'function RokuPayCandidate() as boolean\nreturn false\nend function\n')
        (source / "components/main.xml").write_text('<component name="Main"/>')
        return source

    def test_roku_custom_output_name_keeps_canonical_profile_and_deterministic_payload(self):
        source = self.roku_source()
        (source / "images/debug.pdb").write_bytes(b"not channel content")
        output = self.root / "candidate.zip"
        report = roku.build_package(source, output)
        first = output.read_bytes()
        roku.build_package(source, output)
        self.assertEqual(first, output.read_bytes())
        row = report["package_sizes"][0]
        self.assertEqual(row["artifact"], "candidate.zip")
        self.assertEqual(row["profile"], "roku-channel")
        self.assertEqual(row["archive_ceiling_bytes"], 8 * 1024**2)
        self.assertEqual(json.loads(output.with_name(output.name + ".size.json").read_text()), report)
        with zipfile.ZipFile(output) as package:
            self.assertEqual(package.read("manifest"),
                             b"title=Pleazyng\nmajor_version=3\nminor_version=0\nbuild_version=59\n")
            self.assertEqual(set(package.namelist()),
                             {"manifest", "THIRD_PARTY_NOTICES.md", "components/main.xml", "source/config.brs"})

    def test_roku_oversized_custom_name_does_not_replace_previous_package_or_report(self):
        source = self.roku_source()
        # Incompressible data crosses the real archive ceiling; a renamed ZIP
        # must not fall back to the generic 1 GiB policy or replace old output.
        (source / "images/large.png").write_bytes(os.urandom(8 * 1024**2))
        output = self.root / "candidate.zip"
        output.write_bytes(b"previous package")
        receipt = output.with_name(output.name + ".size.json")
        receipt.write_bytes(b"previous report")
        with self.assertRaisesRegex(ValueError, "archive exceeds"):
            roku.build_package(source, output)
        self.assertEqual(output.read_bytes(), b"previous package")
        self.assertEqual(receipt.read_bytes(), b"previous report")

    def harmony_source(self):
        source = self.root / "harmonyos"
        source.mkdir()
        return source

    def fake_hvigor(self, source, *, unsafe=False, malformed=False, leave_stale=False):
        calls = []
        outputs = source / "entry/build/default/outputs/default"

        def run(command, *, cwd, check):
            self.assertEqual(Path(cwd), source)
            self.assertTrue(check)
            calls.append(command)
            if command[-1] == "clean" and not leave_stale:
                shutil.rmtree(source / "entry/build", ignore_errors=True)
            if command[-1] == "assembleHap":
                outputs.mkdir(parents=True, exist_ok=True)
                for kind in ("signed", "unsigned"):
                    hap = outputs / f"entry-default-{kind}.hap"
                    if malformed:
                        hap.write_bytes(b"not an installable HAP")
                        continue
                    with zipfile.ZipFile(hap, "w") as archive:
                        archive.writestr("ets/modules.abc", b"fixture bytecode")
                        archive.writestr("libs/arm64-v8a/libpleazyng_games.so", b"fixture native code")
                        if unsafe:
                            archive.writestr("libs/arm64-v8a/build-only.a", b"static build input")
            return subprocess.CompletedProcess(command, 0)

        return calls, run

    def test_harmony_release_flags_and_validated_signed_unsigned_outputs(self):
        source = self.harmony_source()
        output = self.root / "release"
        calls, runner = self.fake_hvigor(source)
        with patch.object(harmony.subprocess, "run", runner):
            report = harmony.build(source, output)
        self.assertEqual([call[-1] for call in calls[-2:]], ["clean", "assembleHap"])
        self.assertIn("buildMode=release", calls[-1])
        self.assertIn("debuggable=false", calls[-1])
        self.assertIn("module=entry@default", calls[-1])
        self.assertEqual(report["build_mode"], "release")
        self.assertEqual(len(report["package_sizes"]), 2)
        for row in report["package_sizes"]:
            self.assertEqual(row["profile"], "harmony-package")
            self.assertEqual(row["archive_ceiling_bytes"], 256 * 1024**2)
            self.assertEqual(row["representation"], "zip")
            package = output / row["artifact"]
            original = source / "entry/build/default/outputs/default" / package.name
            self.assertEqual(original.read_bytes(), package.read_bytes())
            digest = hashlib.sha256(package.read_bytes()).hexdigest()
            self.assertIn(f"{digest}  {package.name}\n", (output / "SHA256SUMS").read_text())
            with zipfile.ZipFile(package) as archive:
                self.assertNotIn("package-size.json", archive.namelist())

    def test_harmony_never_publishes_stale_output_after_failed_clean(self):
        source = self.harmony_source()
        previous = source / "entry/build/default/outputs/default/entry-default-signed.hap"
        previous.parent.mkdir(parents=True)
        previous.write_bytes(b"old debug package")
        calls, runner = self.fake_hvigor(source, leave_stale=True)
        output = self.root / "release"
        with patch.object(harmony.subprocess, "run", runner):
            with self.assertRaisesRegex(ValueError, "stale HAP"):
                harmony.build(source, output)
        self.assertNotIn("assembleHap", [command[-1] for command in calls])
        self.assertFalse(output.exists())
        self.assertEqual(previous.read_bytes(), b"old debug package")

    def test_harmony_gate_rejects_static_build_inputs_before_publication(self):
        source = self.harmony_source()
        output = self.root / "release"
        _, runner = self.fake_hvigor(source, unsafe=True)
        with patch.object(harmony.subprocess, "run", runner):
            with self.assertRaisesRegex(ValueError, "build-only file in runtime"):
                harmony.build(source, output)
        self.assertFalse(output.exists())

    def test_harmony_rejects_malformed_hap_instead_of_reporting_unknown_payload(self):
        source = self.harmony_source()
        output = self.root / "release"
        _, runner = self.fake_hvigor(source, malformed=True)
        with patch.object(harmony.subprocess, "run", runner):
            with self.assertRaisesRegex(ValueError, "malformed"):
                harmony.build(source, output)
        self.assertFalse(output.exists())

    def run_vega(self, *, unsafe=False):
        binaries = self.root / "bin"
        binaries.mkdir()
        sdk_stub = '''#!/usr/bin/env python3
import json
import os
from pathlib import Path
import sys
import zipfile
if Path(sys.argv[0]).name == 'vega':
    project = Path(sys.argv[sys.argv.index('--outputDir') + 1])
    template = sys.argv[sys.argv.index('--template') + 1]
    if template == 'basic-turbo-module':
        (project / 'src').mkdir(parents=True)
        (project / 'kepler/turbo-modules').mkdir(parents=True)
        (project / 'dist').mkdir()
        (project / 'package.json').write_text(json.dumps({'dependencies': {}, 'scripts': {}}))
        (project / 'react-native.config.js').write_text('module.exports = {};\\n')
        (project / 'CMakeLists.txt').write_text(
            'set(HEADERS\\n  template.h\\n)\\n'
            'set(SOURCES\\n  template.cpp\\n)\\n'
            'kepler_add_turbo_module_library(PleazyngPrivateNetwork SHARED ${HEADERS} ${SOURCES})\\n')
    else:
        (project / 'src').mkdir(parents=True)
        (project / 'assets').mkdir()
        (project / 'manifest.toml').write_text('title = "Fixture"\\nversion = "0.0.1"\\nbuild-number = 1\\n[[components.interactive]]\\nid = "org.snapetech.fixture.main"\\ncategories = ["com.amazon.category.main"]\\n')
        (project / 'package.json').write_text(json.dumps({'dependencies': {}}))
        (project / 'babel.config.js').write_text('module.exports = {};\\n')
elif sys.argv[1:] == ['ci']:
    dependency = Path('node_modules/mediabunny')
    dependency.mkdir(parents=True)
    (dependency / 'LICENSE').write_text('fixture license')
elif sys.argv[1:] == ['run', 'bundle']:
    Path('web/bundle.js').write_text('fixture bundle')
elif sys.argv[1:] == ['run', 'build:release']:
    for arch in ('aarch64', 'armv7', 'x86_64'):
        directory = Path('build') / (arch + '-release')
        directory.mkdir(parents=True)
        with zipfile.ZipFile(directory / 'fixture.vpkg', 'w') as output:
            output.writestr('assets/bundle.js', b'fixture bundled code')
            if os.environ.get('PLEAZYNG_TEST_UNSAFE_VPKG') == '1':
                output.writestr('libs/build-only.a', b'fixture static SDK library')
'''
        for executable in ("npm", "vega"):
            path = binaries / executable
            path.write_text(sdk_stub)
            path.chmod(0o755)
        output = self.root / "vega-output"
        env = {**os.environ, "PATH": f"{binaries}{os.pathsep}{os.environ.get('PATH', '')}",
               "PLEAZYNG_TEST_UNSAFE_VPKG": "1" if unsafe else "0"}
        completed = subprocess.run(["bash", str(ROOT / "vega/build.sh"), str(output)],
                                   cwd=ROOT, env=env, capture_output=True, text=True)
        return completed, output

    def test_vega_validates_all_three_real_extension_outputs(self):
        completed, output = self.run_vega()
        self.assertEqual(completed.returncode, 0, completed.stdout + completed.stderr)
        report = json.loads((output / "package-size.json").read_text())
        self.assertEqual(len(report["package_sizes"]), 3)
        self.assertEqual(report["violations"], [])
        for row in report["package_sizes"]:
            self.assertEqual(row["profile"], "vega-package")
            self.assertEqual(row["archive_ceiling_bytes"], 512 * 1024**2)
        self.assertEqual(len((output / "SHA256SUMS").read_text().splitlines()), 3)

    def test_vega_failed_final_archive_gate_leaves_no_output_directory(self):
        completed, output = self.run_vega(unsafe=True)
        self.assertNotEqual(completed.returncode, 0)
        self.assertIn("build-only file in runtime", completed.stdout + completed.stderr)
        self.assertFalse(output.exists())


if __name__ == "__main__":
    unittest.main()
