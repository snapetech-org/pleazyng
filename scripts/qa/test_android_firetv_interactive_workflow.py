from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[2]


class AndroidFireTvInteractiveWorkflowTests(unittest.TestCase):
    def test_release_only_mode_checks_the_fire_tv_build_and_artifact(self) -> None:
        workflow = (ROOT / ".github/workflows/android-firetv-interactive-qa.yml").read_text()

        self.assertIn(
            'producer = [job for job in jobs if job.get("name") == "Android release (firetv)"]',
            workflow,
        )
        self.assertIn('artifact.get("name") == "android-variant-firetv"', workflow)
        self.assertIn('raise SystemExit("The Fire TV release build did not succeed.")', workflow)
        self.assertNotIn(
            "Release-only qualification requires a successful canonical Pleazyng build run.",
            workflow,
        )

    def test_same_source_mode_builds_and_runs_the_exact_tv_qa_apk(self) -> None:
        dispatcher = (ROOT / ".github/workflows/foldable-android.yml").read_text()
        workflow = (ROOT / ".github/workflows/android-firetv-interactive-qa.yml").read_text()

        self.assertIn("source_sha: ${{ inputs.build_source && needs.source.outputs.source_sha || '' }}", dispatcher)
        self.assertIn("ref: ${{ inputs.source_sha || github.sha }}", workflow)
        self.assertIn("scripts/flutter/load_sdk_pin.py --github-env", workflow)
        self.assertIn("flutter pub get --enforce-lockfile --no-example", workflow)
        self.assertIn("flutter build apk --debug --target-platform=android-x64", workflow)
        self.assertIn('[[ "$(git rev-parse HEAD)" == "$SOURCE_SHA" ]] || {', workflow)
        self.assertIn('adb -s emulator-5566 uninstall org.snapetech.pleazyng', workflow)
        self.assertIn(
            "MAESTRO_APK_PATH: ${{ inputs.source_sha != '' && format('{0}/pleazyng-tv-maestro.apk', runner.temp)",
            workflow,
        )
        self.assertIn("python3 scripts/maestro/run_maestro_ci.py android-15 --fail-fast", workflow)
        self.assertIn("python3 scripts/maestro/run_maestro_ci.py android-tv-device --fail-fast", workflow)
        self.assertIn('MAESTRO_CAPTURE_ANR_TRACE: "true"', workflow)
        self.assertIn(
            "python3 scripts/maestro/run_maestro_ci.py profile-regressions \\\n            --disposable-emulator --fail-fast",
            workflow,
        )


if __name__ == "__main__":
    unittest.main()
