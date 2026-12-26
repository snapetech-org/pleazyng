"""Execute the Fastlane DSL with a local upload stub; never contact a store."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import unittest
from unittest.mock import Mock, patch

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts"))
import release_all_platforms as release
from stores import submit_amazon_release as delivery

RUBY = shutil.which('ruby')
HARNESS = '''
require 'json'
$lanes = {}
def default_platform(*); end
def platform(*); yield; end
def desc(*); end
def lane(name, &block); $lanes[name] = block; end
def upload_to_amazon_appstore(**options); puts JSON.generate(options); end
load ARGV.fetch(0)
$lanes.fetch(:publish_amazon_appstore).call
'''


@unittest.skipUnless(RUBY, 'Ruby is required for the Fastlane DSL test')
class AmazonStoreLaneTest(unittest.TestCase):
    def test_store_upload_is_after_signed_apk_emulator_qualification(self):
        workflow = (ROOT / '.github/workflows/publish-app-stores.yml').read_text()
        amazon_job = workflow.split('  publish-amazon-appstore:', 1)[1].split('  publish-apple-app-store:', 1)[0]
        emulator_gate = amazon_job.index('Install Android TV emulator image')
        qualification = amazon_job.index('Boot Fire TV emulator and run Amazon APK qualification')
        submission = amazon_job.index("Submit the qualified release")
        self.assertLess(qualification, submission)
        upload = amazon_job.index('Upload the APK without submitting it for review')
        self.assertLess(emulator_gate, qualification)
        self.assertLess(qualification, upload)
        self.assertIn('scripts/qa/test_firetv_emulator.py', amazon_job)
        self.assertIn('if: always()', amazon_job)
        self.assertIn('--profile tablet --receipt pleazyng-amazon-tablet-provenance.json', amazon_job)
        self.assertIn('--profile automotive --receipt pleazyng-amazon-automotive-provenance.json', amazon_job)

    def test_rebuilt_amazon_attestations_bind_frozen_source_and_workflow_source(self):
        workflow = (ROOT / '.github/workflows/publish-app-stores.yml').read_text()
        amazon_job = workflow.split('  publish-amazon-appstore:', 1)[1].split('  publish-apple-app-store:', 1)[0]
        self.assertIn('--pattern SHA256SUMS.txt --pattern platform-reuse-provenance.json', amazon_job)
        self.assertIn(".source_sha == $source and .version == $version and .platforms_complete == true",
                      amazon_job)
        self.assertIn('.rebuild_android == true and (.rebuilt_jobs | index("build-android") != null)',
                      amazon_job)
        self.assertIn('gh attestation verify SHA256SUMS.txt', amazon_job)
        self.assertIn('certificate.sourceRepositoryDigest', amazon_job)
        self.assertIn('--source-digest "$attestation_source_sha"', amazon_job)

    def run_lane(self, app_id):
        environment = {
            'PATH': os.environ.get('PATH', ''),
            'AMAZON_APK_PATH': '/fixture/pleazyng-amazon-firetv.apk',
            'AMAZON_CLIENT_ID': 'fixture-client',
            'AMAZON_CLIENT_SECRET': 'fixture-not-a-real-secret',
        }
        if app_id is not None:
            environment['AMAZON_APPSTORE_APP_ID'] = app_id
        return subprocess.run([RUBY, '-e', HARNESS, str(ROOT / 'fastlane/Fastfile')],
                              capture_output=True, text=True, env=environment)

    def test_upload_targets_amazon_record_and_preserves_console_listing(self):
        app_id = 'amzn1.devportal.mobileapp.' + 'a' * 32
        result = self.run_lane(app_id)
        self.assertEqual(result.returncode, 0, result.stderr)
        options = json.loads(result.stdout)
        self.assertEqual(options['package_name'], app_id)
        for key in ('skip_upload_metadata', 'skip_upload_changelogs', 'skip_upload_images',
                    'skip_upload_screenshots', 'changes_not_sent_for_review'):
            self.assertIs(options[key], True)
        self.assertEqual(options['overwrite_upload_mode'], 'reuse')

    def test_android_package_name_is_rejected_before_upload(self):
        result = self.run_lane('org.snapetech.pleazyng')
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(result.stdout, '')
        self.assertIn('Amazon console App ID', result.stderr)

    def test_missing_record_id_is_not_guessed(self):
        result = self.run_lane(None)
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(result.stdout, '')
        self.assertIn('AMAZON_APPSTORE_APP_ID', result.stderr)


class AutomaticAmazonDeliveryTest(unittest.TestCase):
    def test_github_only_release_wakes_automatic_delivery(self):
        settings = {"AMAZON_APPSTORE_BOOTSTRAP_COMPLETE": "true"}
        with patch.object(release, "configured_repo_variables", return_value=settings), \
             patch.object(release, "command") as command, \
             patch.object(release, "publish_configured_channels") as other_channels:
            result = release.post_release_actions(
                "v3.0.52", "3.0.52", release_sha="a" * 40,
                include_webos_release=True, publish_channels=False, notify_discord=False,
            )
        other_channels.assert_not_called()
        self.assertEqual(result["amazon_appstore_automation"], [
            {"tag": "v3.0.52", "workflow": "deliver-amazon-appstore.yml", "state": "dispatched"},
        ])
        self.assertIn("release_tag=v3.0.52", command.call_args_list[0].args[0])
        self.assertFalse(result["channel_failures"])

    def packages(self):
        return {
            "firetv": {"apk": Mock(), "version_code": 3220},
            "tablet": {"apk": Mock(), "version_code": 500000220},
            "automotive": {"apk": Mock(), "version_code": 1000000220},
        }

    def test_vega_vpkg_build_is_not_classified_as_a_fire_tv_apk(self):
        self.assertIsNone(
            delivery.existing_binary_profile({
                "id": "vega-live",
                "name": "pleazyng-amazon-vega-armv7.vpkg",
                "versionCode": 222,
            })
        )
        with self.assertRaisesRegex(RuntimeError, "no Vega/VPKG name"):
            delivery.existing_binary_profile({"id": "unknown", "name": "APK1", "versionCode": 222})
        self.assertEqual(
            delivery.existing_binary_profile({
                "id": "firetv-live",
                "name": "pleazyng-amazon-firetv.apk",
                "versionCode": 3219,
            }),
            "firetv",
        )

    def amazon_targeting(self, selected_profile=None):
        devices = []
        groups = (("firetv", 102, "Fire TV Stick"), ("tablet", 40, "Fire HD 10"),
                  ("automotive", 2, "BMW Series"))
        for profile, count, label in groups:
            for index in range(count):
                devices.append({"id": f"{profile}-{index}", "name": f"{label} {index}",
                                "status": "TARGETING" if profile == selected_profile else "NOT_TARGETING"})
        devices[-1]["name"] = "Stellantis Jeep Wagoneer"
        for index, name in enumerate(("Fire TV Stick 4K Select", "Fire TV Stick HD (2nd generation)",
                                      "Fire TV Stick 4K", "Fire TV Stick 4K Select")):
            devices.append({"id": f"vega-{index}", "name": name, "status": "DISABLED"})
        return {"amazonDevices": devices, "nonAmazonDevices": [], "otherAndroidDevices": "NOT_TARGETING"}

    def amazon_targeting_subset(self, selected_profile, selected_ids, extra_ids=()):
        targeting = self.amazon_targeting(selected_profile)
        for device in targeting["amazonDevices"]:
            if delivery.device_profile(device["name"]) == selected_profile or device["id"] in extra_ids:
                device["status"] = (
                    "TARGETING" if device["id"] in selected_ids or device["id"] in extra_ids
                    else "NOT_TARGETING"
                )
        return targeting

    def test_disjoint_existing_profile_apks_are_consolidated_in_the_draft(self):
        older_tv = {"id": "tv-old", "versionCode": 3210}
        newest_tv = {"id": "tv-current", "versionCode": 3215}
        tablet = {"id": "tablet", "versionCode": 500000215}
        automotive = {"id": "automotive", "versionCode": 1000000215}
        tv_ids = {f"firetv-{index}" for index in range(102)}
        older_targets = self.amazon_targeting_subset(
            "firetv", {f"firetv-{index}" for index in range(51)}, extra_ids={"tablet-0"}
        )
        newest_targets = self.amazon_targeting_subset("firetv", tv_ids - {f"firetv-{index}" for index in range(51)})
        packages = self.packages()
        for item in packages.values():
            item["apk"].stat.return_value.st_size = 50_000
        firetv_targets = self.amazon_targeting("firetv")
        tablet_targets = self.amazon_targeting("tablet")
        automotive_targets = self.amazon_targeting("automotive")
        store = Mock()
        store.call.side_effect = [
            (None, None), ({"id": "edit"}, "created"),
            ([older_tv, newest_tv, tablet, automotive], None),
            (older_targets, None), (newest_targets, None),
            (newest_tv, "tv-apk"), ({"id": "tv-current", "versionCode": 3220}, None),
            (older_tv, "old-tv-apk"), (None, None),
            (self.amazon_targeting(), "new-tv-targeting"), (None, None), (firetv_targets, None),
            (tablet_targets, "existing-tablet-targeting"),
            (tablet, "tablet-apk"), ({"id": "tablet", "versionCode": 500000220}, None),
            (self.amazon_targeting(), "new-tablet-targeting"), (None, None), (tablet_targets, None),
            (automotive_targets, "existing-automotive-targeting"),
            (automotive, "automotive-apk"), ({"id": "automotive", "versionCode": 1000000220}, None),
            (self.amazon_targeting(), "new-automotive-targeting"), (None, None), (automotive_targets, None),
            ([{"id": "tv-current", "versionCode": 3220},
              {"id": "tablet", "versionCode": 500000220},
              {"id": "automotive", "versionCode": 1000000220}], None),
            ({"listings": {}}, None), ({"id": "edit"}, "before-validation"),
            ({"id": "edit"}, "validated"), ({"id": "edit"}, None),
        ]
        receipt = {}

        self.assertEqual(delivery.submit(store, packages, "v3.0.62", receipt), "submitted_for_review")
        self.assertEqual(receipt["superseded_version_codes"], {"firetv": [3210]})
        self.assertIn(("remove superseded APK from draft", "DELETE", "/edit/apks/tv-old"),
                      [call.args for call in store.call.call_args_list])
        self.assertEqual(store.call.call_args_list[-1].args[1:], ("POST", "/edit/commit"))

    def test_overlapping_existing_profile_apks_are_rejected_without_writes(self):
        first = {"id": "tv-old", "versionCode": 3210}
        second = {"id": "tv-current", "versionCode": 3215}
        targets = self.amazon_targeting("firetv")
        store = Mock()
        store.call.side_effect = [(targets, None), (targets, None)]

        with self.assertRaisesRegex(RuntimeError, "overlap device targeting"):
            delivery.validate_profile_variants(store, "/edit", [first, second], "firetv")
        self.assertEqual(store.call.call_count, 2)

    def test_unclassified_legacy_targets_are_preserved_by_device_id(self):
        older = {"id": "tv-old", "versionCode": 3210}
        newer = {"id": "tv-current", "versionCode": 3215}
        first = self.amazon_targeting_subset("firetv", {"firetv-0"})
        second = self.amazon_targeting_subset("firetv", {"firetv-1"})
        legacy_catalog = [
            {"id": "legacy-hisense", "name": "Unclassified Device A", "status": "NOT_TARGETING"},
            {"id": "legacy-echo", "name": "Unclassified Device B", "status": "NOT_TARGETING"},
            {"id": "legacy-tcl", "name": "Unclassified Device C", "status": "NOT_TARGETING"},
        ]
        first["amazonDevices"].extend(
            [dict(legacy_catalog[0], status="TARGETING"), *legacy_catalog[1:]]
        )
        second["amazonDevices"].extend(
            [legacy_catalog[0], dict(legacy_catalog[1], status="TARGETING"), legacy_catalog[2]]
        )
        store = Mock()
        store.call.side_effect = [(first, None), (second, None)]

        targeting_cache = {}
        retained = delivery.validate_profile_variants(
            store, "/edit", [older, newer], "firetv", targeting_cache=targeting_cache
        )

        self.assertEqual(retained, {"legacy-hisense", "legacy-echo"})
        self.assertEqual(store.call.call_count, 2)
        self.assertEqual(targeting_cache, {"tv-old": first, "tv-current": second})

        replacement = self.amazon_targeting("firetv")
        replacement["amazonDevices"].extend(legacy_catalog)
        expected = json.loads(json.dumps(replacement))
        expected["amazonDevices"][-3]["status"] = "TARGETING"
        expected["amazonDevices"][-2]["status"] = "TARGETING"
        store.call.side_effect = [(replacement, "read-targets"), (None, None), (expected, None)]
        store.reset_mock()
        receipt = {}

        delivery.target_binary(
            store, "/edit", {"id": "tv-next"}, "firetv", receipt,
            retained_legacy_device_ids=retained,
        )

        targeted = {
            device["id"] for device in store.call.call_args_list[1].kwargs["payload"]["amazonDevices"]
            if device["status"] == "TARGETING"
        }
        self.assertEqual(receipt["firetv_targeted_devices"], 104)
        self.assertTrue({"legacy-hisense", "legacy-echo"}.issubset(targeted))
        self.assertNotIn("legacy-tcl", targeted)

    def test_missing_legacy_target_blocks_replacement(self):
        store = Mock()
        store.call.return_value = (self.amazon_targeting("firetv"), "read-targets")

        with self.assertRaisesRegex(RuntimeError, "refusing to drop compatibility"):
            delivery.target_binary(
                store, "/edit", {"id": "tv-next"}, "firetv", {},
                retained_legacy_device_ids={"missing-legacy-device"},
            )

        self.assertEqual(store.call.call_count, 1)

    def test_catalog_drift_reports_unclassified_device_names_before_writes(self):
        targeting = self.amazon_targeting("firetv")
        firetv_devices = [
            device for device in targeting["amazonDevices"]
            if delivery.device_profile(device["name"]) == "firetv"
        ]
        removed_ids = {device["id"] for device in firetv_devices[:16]}
        targeting["amazonDevices"] = [
            device for device in targeting["amazonDevices"] if device["id"] not in removed_ids
        ]
        targeting["amazonDevices"].append(
            {"id": "new-windows", "name": "Windows 11", "status": "NOT_TARGETING"}
        )
        store = Mock()
        store.call.return_value = (targeting, "read-targets")

        with self.assertRaisesRegex(
            ValueError,
            r"firetv model catalog changed: expected 102, found 86.*"
            r"new-windows: Windows 11",
        ):
            delivery.validate_profile_variants(
                store, "/edit", [{"id": "current", "versionCode": 3220}], "firetv"
            )

        self.assertEqual(store.call.call_count, 1)

    def test_current_amazon_fire_tv_catalog_names_are_classified(self):
        tv_names = (
            "Toshiba C350 / Toshiba M550 / Hisense QD6QF / Hisense QD7QF",
            "Echo Show 16",
            "Xiaomi TV F 2026 / Xiaomi TV F Pro 2026",
            "Xiaomi 2K LED/QLED",
            "Amazon Ember Artline EU",
            "Panasonic W70B LED 4K TV",
            "Echo Show 21",
            "TITA-EU-2K-FOS14-A950",
            "Insignia 4K FTV (2025)",
            "Xiaomi 4K60Hz LED/QLED",
            "Amazon Ember Artline",
            "Hisense A4NF",
            "Hisense 4K (2025)",
            "Echo Show 15 (Gen 2)",
            "Toshiba G700",
            "TCL QM64L Premium QD-Mini LED TV",
        )
        tablet_names = (
            "Alexa Tablet 12 Pro",
            "Alexa Tablet 12 Pro-U",
            "Alexa Tablet 8, Amazon Kids Tablet 8-U",
            "Alexa Tablet 11, Amazon Kids Tablet 11",
            "Alexa Tablet 11, Amazon Kids Tablet 11-U",
            "Alexa Tablet 8, Amazon Kids Tablet 8",
        )
        self.assertTrue(all(delivery.device_profile(name) == "firetv" for name in tv_names))
        self.assertTrue(all(delivery.device_profile(name) == "tablet" for name in tablet_names))
        self.assertIsNone(delivery.device_profile("Windows 11"))

    def test_three_device_profiles_are_added_in_one_edit(self):
        old = {"id": "previous", "versionCode": 3209}
        firetv = {"id": "previous", "versionCode": 3220}
        tablet = {"id": "tablet", "versionCode": 500000220}
        automotive = {"id": "automotive", "versionCode": 1000000220}
        initial = self.amazon_targeting()
        firetv_targets = self.amazon_targeting("firetv")
        tablet_targets = self.amazon_targeting("tablet")
        auto_targets = self.amazon_targeting("automotive")
        packages = self.packages()
        for item in packages.values():
            item["apk"].stat.return_value.st_size = 50_000
        store = Mock()
        store.call.side_effect = [
            (None, None), ({"id": "edit"}, "created"),
            ([old, {"id": "vega", "name": "VPKG1", "versionCode": 222}], None),
            (initial, "existing-tv-target"), (old, "old-etag"), (firetv, None), (initial, "tv-target"),
            (None, None), (firetv_targets, None), (tablet, None), (initial, "tablet-target"),
            (None, None), (tablet_targets, None), (automotive, None), (initial, "auto-target"),
            (None, None), (auto_targets, None),
            ([firetv, tablet, automotive,
              {"id": "vega", "name": "pleazyng-vega.vpkg", "versionCode": 222}], None),
            ({"listings": {}}, None), ({"id": "edit"}, "before-validation"),
            ({"id": "edit"}, "validated"), ({"id": "edit"}, None),
        ]
        receipt = {}
        self.assertEqual(delivery.submit(store, packages, "v3.0.61", receipt), "submitted_for_review")
        calls = store.call.call_args_list
        uploads = [call for call in calls if call.args[1:] == ("POST", "/edit/apks/upload")]
        self.assertEqual(len(uploads), 2)
        self.assertEqual(calls[-1].args[1:], ("POST", "/edit/commit"))
        self.assertEqual(calls[-1].kwargs["etag"], "validated")
        self.assertEqual(receipt["previous_version_codes"], {"firetv": 3209})
        self.assertEqual(receipt["ignored_vega_build_numbers"], [222])
        self.assertEqual(receipt["firetv_targeted_devices"], 102)
        self.assertEqual(receipt["vega_catalog_devices"], 4)
        self.assertEqual(receipt["tablet_targeted_devices"], 40)
        self.assertEqual(receipt["automotive_targeted_devices"], 2)

    def test_large_replacement_preserves_existing_firetv_targeting(self):
        old = {"id": "previous", "versionCode": 3209}
        new = {"id": "new", "versionCode": 3220}
        targets = {"amazonDevices": [{"id": "tv-device", "status": "TARGETING"}]}
        apk = Mock()
        apk.stat.return_value.st_size = 910_794_926
        store = Mock()
        store.call.side_effect = [
            (targets, "old-target"), ({"fileId": "file"}, None), (new, None),
            (old, "old-apk"), (None, None), ({}, "new-target"), (None, None), (targets, None),
        ]
        delivery.replace_binary(store, "/edit", old, apk, 3220)
        calls = store.call.call_args_list
        self.assertEqual(calls[1].args[1:], ("POST", "/edit/apks/large/upload"))
        self.assertEqual(calls[2].kwargs["payload"], {"fileId": "file"})
        self.assertEqual(calls[4].args[1:], ("DELETE", "/edit/apks/previous"))
        self.assertEqual(calls[6].kwargs, {"payload": targets, "etag": "new-target"})

    def test_large_replacement_reuses_preflight_targeting(self):
        old = {"id": "old", "versionCode": 3219}
        updated = {"id": "new", "versionCode": 3220}
        targeting = self.amazon_targeting("firetv")
        apk = Mock()
        apk.stat.return_value.st_size = delivery.LARGE_APK_BYTES + 1
        store = Mock()
        store.call.side_effect = [
            ({"fileId": "upload"}, None),
            (updated, None),
            (None, "old-apk-etag"),
            (None, None),
            (targeting, "new-target-etag"),
            (targeting, None),
        ]

        result = delivery.replace_binary(
            store, "/edit", old, apk, 3220, existing_targeting=targeting
        )

        self.assertEqual(result, updated)
        self.assertNotIn(
            "read existing targeting",
            [call.args[0] for call in store.call.call_args_list],
        )
        self.assertEqual(store.call.call_count, 6)

    def test_open_operator_edit_is_never_modified(self):
        store = Mock()
        store.call.return_value = ({"id": "operator-edit"}, "operator")
        with self.assertRaisesRegex(RuntimeError, "has an open edit"):
            delivery.submit(store, self.packages(), "v3.0.61", {})
        store.call.assert_called_once_with("read open edit", "GET")

    def test_large_attach_waits_for_the_same_uploaded_file(self):
        not_ready = delivery.AmazonError("attach", 400, {"errors": [{"errorCode": "asset_not_ready"}]})
        updated = {"id": "new", "versionCode": 3210}
        store = Mock()
        store.call.side_effect = [not_ready, not_ready, (updated, None)]
        with patch.object(delivery.time, "sleep") as sleep:
            self.assertEqual(delivery.attach_large_binary(store, "/edit", "uploaded-file"), updated)
        self.assertEqual([attempt.args for attempt in sleep.call_args_list], [(2,), (4,)])
        for attempt in store.call.call_args_list:
            self.assertEqual(attempt.args, ("attach large APK", "POST", "/edit/apks/attach"))
            self.assertEqual(attempt.kwargs, {"payload": {"fileId": "uploaded-file"}})

    def test_large_attach_does_not_retry_other_errors(self):
        store = Mock()
        store.call.side_effect = delivery.AmazonError("attach", 400, {"errors": [{"errorCode": "invalid_apk"}]})
        with patch.object(delivery.time, "sleep") as sleep:
            with self.assertRaisesRegex(delivery.AmazonError, "invalid_apk"):
                delivery.attach_large_binary(store, "/edit", "uploaded-file")
        sleep.assert_not_called()
        store.call.assert_called_once()

    def test_version_already_current_or_newer_clears_only_the_new_draft(self):
        store = Mock()
        store.call.side_effect = [
            (None, None), ({"id": "ours"}, "created"),
            ([{"id": "live-firetv", "versionCode": 3221},
              {"id": "live-vega", "name": "VPKG1", "versionCode": 222},
              {"id": "live-tablet", "versionCode": 500000221},
              {"id": "live-auto", "versionCode": 1000000221}], None),
            ({"id": "ours"}, "latest"), (None, None),
        ]
        receipt = {}
        self.assertEqual(
            delivery.submit(store, self.packages(), "v3.0.61", receipt),
            "already_current_or_newer",
        )
        self.assertEqual(receipt["ignored_vega_build_numbers"], [222])
        store.call.assert_called_with("remove task draft", "DELETE", "/ours", etag="latest")

    def test_only_missing_required_notes_are_filled(self):
        target = {"language": "en_US", "title": "Pleazyng", "recentChanges": ""}
        store = Mock()
        store.call.side_effect = [
            ({"listings": {"en_US": target, "fr_FR": {"recentChanges": "Existing notes"}}}, None),
            (target.copy(), "listing"), (None, None),
        ]
        delivery.fill_required_release_notes(store, "/edit", "v3.0.51")
        store.call.assert_called_with(
            "set required release notes", "PUT", "/edit/listings/en_US", etag="listing",
            payload={**target, "recentChanges": "Pleazyng 3.0.51 for Fire TV, Fire tablets, and Amazon Automotive. "
                     "Full release notes are available in the Pleazyng project on GitHub."},
        )

    def test_ambiguous_commit_preserves_the_edit_for_reconciliation(self):
        packages = self.packages()
        for item in packages.values():
            item["apk"].stat.return_value.st_size = 50_000
        old = {"id": "previous", "versionCode": 3209}
        firetv = {"id": "previous", "versionCode": 3220}
        tablet = {"id": "tablet", "versionCode": 500000220}
        automotive = {"id": "automotive", "versionCode": 1000000220}
        initial = self.amazon_targeting()
        firetv_targets = self.amazon_targeting("firetv")
        tablet_targets = self.amazon_targeting("tablet")
        auto_targets = self.amazon_targeting("automotive")
        store = Mock()
        store.call.side_effect = [
            (None, None), ({"id": "edit"}, "created"), ([old], None),
            (initial, "existing-tv-target"), (old, "old-apk"), (firetv, None), (initial, "tv-target"), (None, None),
            (firetv_targets, None), (tablet, None), (initial, "tablet-target"), (None, None),
            (tablet_targets, None), (automotive, None), (initial, "auto-target"), (None, None),
            (auto_targets, None), ([firetv, tablet, automotive], None), ({"listings": {}}, None),
            ({"id": "edit"}, "before-validation"), ({"id": "edit"}, "validated"),
            TimeoutError("commit response lost"),
        ]
        receipt = {}
        with self.assertRaises(TimeoutError):
            delivery.submit(store, packages, "v3.0.61", receipt)
        self.assertTrue(receipt["commit_attempted"])
        self.assertEqual(store.call.call_args.args[1:], ("POST", "/edit/commit"))


if __name__ == '__main__':
    unittest.main()
