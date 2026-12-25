from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[2]


class AndroidLegacyInteractiveWorkflowTests(unittest.TestCase):
    def test_dispatcher_routes_source_qa_to_the_api_28_lane(self) -> None:
        dispatcher = (ROOT / ".github/workflows/foldable-android.yml").read_text()
        workflow = (ROOT / ".github/workflows/android-legacy-interactive-qa.yml").read_text()

        self.assertIn("- android-legacy", dispatcher)
        self.assertIn("uses: ./.github/workflows/android-legacy-interactive-qa.yml", dispatcher)
        self.assertIn("source_sha: ${{ needs.source.outputs.source_sha }}", dispatcher)
        legacy_job = dispatcher.split("  android-legacy:", 1)[1].split("\n  ios:", 1)[0]
        self.assertNotIn(
            "source_sha: ${{ inputs.build_source && needs.source.outputs.source_sha || '' }}",
            legacy_job,
        )
        self.assertIn("inputs.target == 'android-legacy'", dispatcher)
        self.assertNotIn("inputs.target == 'all' && inputs.source_sha != ''", dispatcher)
        self.assertIn("ref: ${{ inputs.source_sha || github.sha }}", workflow)
        self.assertIn("path: .qa-workflow-tools", workflow)
        self.assertIn("ref: ${{ github.sha }}", workflow)
        self.assertIn("working-directory: .qa-workflow-tools", workflow)
        self.assertIn("The legacy Android interaction lane requires a full 40-character source SHA.", workflow)
        self.assertIn("system-images;android-28;google_apis;x86_64", workflow)
        self.assertIn("test -c /dev/kvm", workflow)
        self.assertIn("python3 scripts/maestro/run_maestro_ci.py android-9", workflow)
        self.assertIn("android-9 --fail-fast", workflow)
        self.assertIn(
            "profile-regressions --disposable-emulator --fail-fast",
            workflow,
        )
        self.assertNotIn("capture_android_emulator_diagnostics.py", workflow)
        self.assertIn('android-9-crash-log.txt', workflow)
        self.assertIn('android-9-failure.xml', workflow)
        self.assertIn('"interaction_apk_sha256"', workflow)
        self.assertIn("legacy-qualification.json", workflow)
        self.assertIn("MAESTRO_UNINSTALL_BEFORE_INSTALL=true", workflow)
        self.assertIn("GH_TOKEN: ${{ github.token }}", workflow)
        self.assertIn("persist-credentials: false", workflow)


if __name__ == "__main__":
    unittest.main()
