#!/usr/bin/env python3

from pathlib import Path
import unittest


ROOT_DIR = Path(__file__).resolve().parents[2]


class IOSInteractiveQAWorkflowTests(unittest.TestCase):
    def test_dispatcher_uses_the_verified_hosted_simulator_lane(self) -> None:
        dispatcher = (ROOT_DIR / ".github/workflows/foldable-android.yml").read_text()
        workflow = (ROOT_DIR / ".github/workflows/ios-interactive-qa.yml").read_text()
        firetv = dispatcher.split("  firetv:\n", maxsplit=1)[1].split("  ios:\n", maxsplit=1)[0]
        ios = dispatcher.split("  ios:\n", maxsplit=1)[1].split("  tablet:\n", maxsplit=1)[0]

        self.assertIn("- ios", dispatcher)
        self.assertIn("inputs.target == 'ios'", dispatcher)
        self.assertIn("uses: ./.github/workflows/ios-interactive-qa.yml", dispatcher)
        self.assertIn("build_source: ${{ inputs.build_source }}", ios)
        self.assertNotIn("source_app_run_id:", firetv)
        self.assertNotIn("source_app_run_attempt:", firetv)
        self.assertIn("source_app_run_id: ${{ inputs.ios_app_run_id }}", ios)
        self.assertIn("source_app_run_attempt: ${{ inputs.ios_app_run_attempt }}", ios)
        self.assertIn("runs-on: macos-26", workflow)
        self.assertIn("build_source:\n        description:", workflow)
        self.assertIn("type: boolean", workflow)
        self.assertNotIn("inputs.source_sha", workflow)
        self.assertIn("name: iOS source app build", workflow)
        source_build = workflow.split("  ios-source-build:\n", maxsplit=1)[1].split("  ios:\n", maxsplit=1)[0]
        self.assertIn("runs-on: macos-26", source_build)
        self.assertIn("hosted-xcode-version: '26.5'", source_build)
        self.assertNotIn("require-duo-sdk: 'true'", source_build)
        self.assertNotIn("runs-on: xcode-27", source_build)
        self.assertIn("'iOS interactive qualification / iOS source app build'", workflow)
        self.assertIn("ref: ${{ github.sha }}", workflow)
        self.assertIn("name: Verify the exact source identity", workflow)
        self.assertIn('[[ "$SOURCE_SHA" == "$GITHUB_SHA" ]]', workflow)
        self.assertIn('echo "$RUNNER_TEMP/cocoapods-bin" >> "$GITHUB_PATH"', workflow)
        self.assertIn("uses: ./.github/actions/apple-native-reliability", workflow)
        self.assertIn("defer-older-iphone-smoke: 'true'", workflow)
        self.assertIn("candidate-source-sha: ${{ github.sha }}", source_build)
        self.assertIn("needs: ios-source-build", workflow)
        self.assertIn("inputs.build_source && github.run_id", workflow)
        self.assertIn(
            "ios-compatibility-app-${{ inputs.source_app_run_id != '' && inputs.source_app_run_id || inputs.build_source && github.run_id || inputs.release_run }}",
            workflow,
        )
        self.assertIn("verify_ios_compatibility_checkpoint.py checkpoint", workflow)
        self.assertIn(".maestro/flows\n", workflow)
        self.assertIn("Start the seeded Jellyfin fixture for iOS flows", workflow)
        self.assertIn("brew install colima docker qemu", workflow)
        self.assertIn("colima start --vm-type=qemu", workflow)
        self.assertIn("source_app_run_id:", workflow)
        self.assertIn("source_app_run_attempt:", workflow)
        self.assertIn("inputs.source_app_run_id == ''", workflow)
        self.assertIn("inputs.source_app_run_id != ''", workflow)
        self.assertIn("--run-id \"$RELEASE_RUN_ID\"", workflow)
        self.assertIn("--run-attempt \"$RELEASE_RUN_ATTEMPT\"", workflow)
        producer_step = workflow.split(
            "name: Verify the successful iOS app producer attempt", maxsplit=1
        )[1].split("name: Download the same-run iOS simulator app", maxsplit=1)[0]
        self.assertIn(
            'gh api "repos/$GITHUB_REPOSITORY/actions/runs/$RELEASE_RUN_ID" --jq \'.head_sha\'',
            producer_step,
        )
        self.assertIn('--workflow-sha "$PRODUCER_WORKFLOW_SHA"', producer_step)
        self.assertIn('--product-source-sha "$PRODUCT_SOURCE_SHA"', producer_step)
        self.assertIn('[[ -n "$SOURCE_APP_RUN_ID" && -n "$SOURCE_APP_RUN_ATTEMPT" ]]', workflow)
        iphone_flow = workflow.split(
            "name: Run the complete iPhone Maestro flow suite", maxsplit=1
        )[1].split("name: Create and install the iPad simulator app", maxsplit=1)[0]
        self.assertIn("timeout-minutes: 75", iphone_flow)
        self.assertIn('MAESTRO_DRIVER_STARTUP_TIMEOUT: "300000"', iphone_flow)
        self.assertIn(".maestro/flows", iphone_flow)
        self.assertIn('test "$RUNNER_ENVIRONMENT" = github-hosted', workflow)
        self.assertIn('maestro --device "$IOS_SIMULATOR_ID" test', workflow)
        self.assertIn('["xcrun", "simctl", "list", "devicetypes"]', workflow)
        self.assertIn('iPad Pro', workflow)
        self.assertIn('IPADOS_SIMULATOR_ID=$simulator_id', workflow)
        self.assertIn('maestro --device "$IPADOS_SIMULATOR_ID" test', workflow)
        self.assertIn("$RUNNER_TEMP/maestro-ipados", workflow)
        ipad_flow = workflow.split(
            "name: Run the complete iPad Maestro flow suite", maxsplit=1
        )[1].split("name: Capture iOS simulator diagnostics", maxsplit=1)[0]
        self.assertIn('MAESTRO_DRIVER_STARTUP_TIMEOUT: "300000"', ipad_flow)
        self.assertIn("timeout-minutes: 75", ipad_flow)
        self.assertIn(".maestro/flows", ipad_flow)


if __name__ == "__main__":
    unittest.main()
