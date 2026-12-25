"""Run the Apple Fastlane DSL against in-memory App Store Connect stubs."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts"))
from verify_focused_apple_store_run import verify_run

RUBY = shutil.which('ruby')
HARNESS = r'''
require 'json'
$lanes = {}
def default_platform(*); end
def platform(*); yield; end
def desc(*); end
def lane(name, &block); $lanes[name] = block; end

module FastlaneCore
  class IpaFileAnalyser
    def self.fetch_info_plist_file(_path)
      JSON.parse(File.read(ENV.fetch('FIXTURE_PLIST')))
    end
  end
end

module Spaceship
  module ConnectAPI
    App = Struct.new(:id, :bundle_id)
    BuildRecord = Struct.new(:id, :app_id, :bundle_id, :app_version, :version,
                             :platform, :processing_state, :uploaded_date)
    class << self
      attr_accessor :token
      def get_app(app_id:)
        [App.new(app_id, 'org.snapetech.pleazyng')]
      end
    end
    class Build
      def self.all(**query)
        return [] if ENV.fetch('BUILD_MODE') == 'absent' && !File.exist?(ENV.fetch('UPLOAD_MARKER'))
        [BuildRecord.new('asc-build-1', query.fetch(:app_id), 'org.snapetech.pleazyng',
                         query.fetch(:version), query.fetch(:build_number),
                         query.fetch(:platform), 'VALID', '2026-11-11T00:00:00Z')]
      end
    end
  end
end

Token = Struct.new(:expired?)
def app_store_connect_api_key(**_options)
  Spaceship::ConnectAPI.token = Token.new(false)
  { key_id: 'fixture' }
end
def upload_to_app_store(**options)
  File.write(ENV.fetch('UPLOAD_MARKER'), JSON.generate(options))
end

load ARGV.fetch(0)
$lanes.fetch(:upload_appstore_build).call
'''


@unittest.skipUnless(RUBY, 'Ruby is required for the Fastlane DSL test')
class AppleStoreLaneTest(unittest.TestCase):
    def run_lane(self, mode):
        with tempfile.TemporaryDirectory(prefix='apple-store-lane-', dir=ROOT) as temporary:
            directory = Path(temporary)
            ipa = directory / 'signed.ipa'
            ipa.write_bytes(b'signed fixture bytes')
            plist = directory / 'Info.json'
            plist.write_text(json.dumps({
                'CFBundleIdentifier': 'org.snapetech.pleazyng',
                'CFBundleShortVersionString': '3.0.31',
                'CFBundleVersion': '190', 'DTPlatformName': 'iphoneos',
            }))
            receipt = directory / 'receipt.json'
            marker = directory / 'upload.json'
            env = {
                'PATH': os.environ.get('PATH', ''), 'FIXTURE_PLIST': str(plist),
                'APPLE_IPA_PATH': str(ipa), 'APPLE_STORE_PLATFORM': 'ios',
                'APPLE_RELEASE_TAG': 'v3.0.31', 'APPLE_PROCESSING_RECEIPT_PATH': str(receipt),
                'APPLE_API_KEY_ID': 'fixture', 'APPLE_API_ISSUER_ID': 'fixture',
                'APPLE_API_PRIVATE_KEY': 'fixture', 'GITHUB_RUN_ID': '123',
                'GITHUB_RUN_ATTEMPT': '2', 'BUILD_MODE': mode, 'UPLOAD_MARKER': str(marker),
            }
            result = subprocess.run([RUBY, '-e', HARNESS, str(ROOT / 'fastlane/Fastfile')],
                                    capture_output=True, text=True, env=env, cwd=ROOT)
            self.assertEqual(result.returncode, 0, result.stderr)
            return json.loads(receipt.read_text()), json.loads(marker.read_text()) if marker.exists() else None

    def test_existing_exact_valid_build_skips_transport_and_emits_receipt(self):
        receipt, upload = self.run_lane('valid')
        self.assertIsNone(upload)
        self.assertEqual(receipt['processing_state'], 'VALID')
        self.assertEqual(receipt['marketing_version'], '3.0.31')
        self.assertEqual(receipt['build_number'], '190')
        self.assertEqual(receipt['asc_linkage'], 'existing_version_build_identity')

    def test_absent_build_uploads_without_review_then_checks_processing(self):
        receipt, upload = self.run_lane('absent')
        self.assertEqual(upload['app_identifier'], 'org.snapetech.pleazyng')
        self.assertIs(upload['submit_for_review'], False)
        self.assertIs(upload['run_precheck_before_submit'], False)
        self.assertIs(upload['skip_app_version_update'], True)
        self.assertEqual(receipt['asc_linkage'], 'transported_this_run')


class FocusedAppleStoreRunTest(unittest.TestCase):
    def setUp(self):
        self.repository = "snapetech-org/pleazyng"
        self.run_path = f"repos/{self.repository}/actions/runs/82"
        self.sha = "a" * 40
        self.run = {
            "id": 82, "repository": {"id": 1433487464}, "head_repository": {"id": 1433487464},
            "head_branch": "main", "path": ".github/workflows/build.yml",
            "event": "workflow_dispatch", "status": "completed", "conclusion": "success",
            "run_attempt": 2, "head_sha": self.sha,
            "display_title": "action:release:pool:public:mode:ios-store:tag:v3.0.50",
        }
        self.signing_job = {
            "name": "build-ios", "conclusion": "success", "steps": [
                {"name": "Attest signed iOS App Store IPA", "conclusion": "success"},
                {"name": "Upload IPA", "conclusion": "success"},
            ],
        }
        self.artifact = {"name": "ios-ipa", "expired": False}
        self.responses = {
            self.run_path: self.run,
            f"{self.run_path}/attempts/2/jobs?per_page=100": {"jobs": [
                {"name": "Validate release request", "conclusion": "success", "steps": [
                    {"name": "Validate immutable release tag against trusted main", "conclusion": "success"},
                ]},
                self.signing_job,
            ]},
            f"{self.run_path}/artifacts?per_page=100": {"artifacts": [self.artifact]},
        }

    def source(self, platform="ios"):
        return verify_run("82", self.repository, "v3.0.50", platform, self.responses.__getitem__)

    def test_verified_platform_run_returns_workflow_sha_and_attempt(self):
        self.assertEqual(self.source(), (2, self.sha))

    def test_accepts_generic_title_for_focused_release_dispatch(self):
        self.run["display_title"] = "action:release:pool:public:tag:v3.0.50"
        self.assertEqual(self.source(), (2, self.sha))

    def test_accepts_hybrid_pool_for_focused_signing_run(self):
        self.run["display_title"] = "action:release:pool:hybrid:tag:v3.0.50"
        self.assertEqual(self.source(), (2, self.sha))

    def test_rejects_a_run_for_the_other_platform(self):
        with self.assertRaisesRegex(ValueError, "this platform and release"):
            self.source("tvos")

    def test_rejects_a_run_without_a_successful_attestation_step(self):
        self.signing_job["steps"][0]["conclusion"] = "skipped"
        with self.assertRaisesRegex(ValueError, "Attest signed iOS"):
            self.source()

    def test_rejects_an_expired_build_artifact(self):
        self.artifact["expired"] = True
        with self.assertRaisesRegex(ValueError, "unexpired platform artifact"):
            self.source()

    def test_exact_focused_build_upload_does_not_require_a_published_release(self):
        workflow = (ROOT / ".github/workflows/publish-app-stores.yml").read_text()
        focused = workflow.split('if [[ -n "$APPLE_SOURCE_RUN" ]]; then', 1)[1].split("exit 0", 1)[0]
        self.assertIn("verify_focused_apple_store_run.py", focused)
        self.assertNotIn("release_json", focused)
        self.assertLess(workflow.index('if [[ -n "$APPLE_SOURCE_RUN" ]]; then'),
                        workflow.index('release_json=$(gh api'))

    def test_app_store_draft_preparation_does_not_require_a_published_release(self):
        workflow = (ROOT / ".github/workflows/prepare-apple-review.yml").read_text()
        validation = workflow.split("- name: Validate the published release and exact processing run", 1)[1]
        validation = validation.split("- name: Inspect App Store Connect build numbers", 1)[0]
        self.assertIn('if [[ "$PREPARE_UPDATE_DRAFT" != true && "$INSPECT_ONLY" != true &&', validation)
        self.assertIn('gh api "repos/$GITHUB_REPOSITORY/releases/tags/$RELEASE_TAG"', validation)

    def test_screenshot_staging_does_not_require_a_github_release_lookup(self):
        workflow = (ROOT / ".github/workflows/prepare-apple-review.yml").read_text()
        validation = workflow.split("- name: Validate the published release and exact processing run", 1)[1]
        validation = validation.split("- name: Inspect App Store Connect build numbers", 1)[0]
        self.assertIn('-z "$CAPTURE_RUN" && -z "$TVOS_CAPTURE_RUN" ]]; then', validation)

    def test_apple_review_actions_do_not_require_github_draft_release_lookup(self):
        workflow = (ROOT / ".github/workflows/prepare-apple-review.yml").read_text()
        validation = workflow.split("- name: Validate the published release and exact processing run", 1)[1]
        validation = validation.split("- name: Inspect App Store Connect build numbers", 1)[0]
        self.assertIn('"$ADD_FOR_REVIEW" != true &&', validation)
        self.assertIn('exact processed Apple build and source-tag checks below', validation)

    def test_automatic_update_submission_keeps_published_release_notes_lookup(self):
        workflow = (ROOT / ".github/workflows/prepare-apple-review.yml").read_text()
        validation = workflow.split("- name: Validate the published release and exact processing run", 1)[1]
        validation = validation.split("- name: Inspect App Store Connect build numbers", 1)[0]
        self.assertIn('( "$SUBMIT_FOR_REVIEW" != true || "$AUTOMATIC_UPDATE" == true ) &&', validation)
        self.assertIn("jq -r '.body // \"\"' <<< \"$release_json\" > \"$RUNNER_TEMP/apple-release-notes.txt\"", validation)

    def test_mac_review_preparation_accepts_signed_workflow_run_title(self):
        workflow = (ROOT / ".github/workflows/prepare-apple-review.yml").read_text()
        self.assertIn('workflow=macos-app-store-signed.yml', workflow)
        self.assertIn('title="action:build:pool:private:tag:$RELEASE_TAG"', workflow)


if __name__ == '__main__':
    unittest.main()
