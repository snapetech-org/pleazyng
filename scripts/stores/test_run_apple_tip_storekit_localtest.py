#!/usr/bin/env python3
"""Focused guards for the Apple developer-tip StoreKitTest LOCALTEST flow."""

from __future__ import annotations

import importlib.util
import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch


ROOT = Path(__file__).resolve().parents[2]
SCRIPT_PATH = ROOT / "scripts/stores/run_apple_tip_storekit_localtest.py"
SPEC = importlib.util.spec_from_file_location("run_apple_tip_storekit_localtest", SCRIPT_PATH)
assert SPEC is not None and SPEC.loader is not None
localtest = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(localtest)
CATALOG_PATH = ROOT / localtest.CATALOG_PATH
TEST_SOURCE_PATH = ROOT / localtest.TEST_SOURCE_PATH
APP_UI_CATALOG_PATH = ROOT / localtest.APP_UI_CATALOG_PATH
APP_UI_TEST_SOURCE_PATH = ROOT / localtest.APP_UI_TEST_SOURCE_PATH
WORKFLOW = (ROOT / ".github/workflows/apple-billing-sandbox.yml").read_text(encoding="utf-8")
RUNNER_SOURCE = SCRIPT_PATH.read_text(encoding="utf-8")
TEST_SOURCE = TEST_SOURCE_PATH.read_text(encoding="utf-8")
APP_UI_TEST_SOURCE = APP_UI_TEST_SOURCE_PATH.read_text(encoding="utf-8")


class AppleTipStoreKitLocalTestTests(unittest.TestCase):
    def test_catalog_contains_exact_usa_consumable_tip_products(self) -> None:
        self.assertEqual(localtest.storekit_tip_catalog(CATALOG_PATH), localtest.TIP_PRODUCTS)
        self.assertEqual(len(json.loads(CATALOG_PATH.read_text(encoding="utf-8"))["products"]), 3)

    def test_catalog_rejects_wrong_price_type_extra_sku_and_storefront(self) -> None:
        original = json.loads(CATALOG_PATH.read_text(encoding="utf-8"))
        cases = []
        changed_price = json.loads(json.dumps(original))
        changed_price["products"][0]["displayPrice"] = "2.99"
        cases.append(changed_price)
        changed_type = json.loads(json.dumps(original))
        changed_type["products"][1]["type"] = "NonConsumable"
        cases.append(changed_type)
        extra_product = json.loads(json.dumps(original))
        extra_product["products"].append(dict(extra_product["products"][0]))
        cases.append(extra_product)
        wrong_storefront = json.loads(json.dumps(original))
        wrong_storefront["settings"]["_storefront"] = "CAN"
        cases.append(wrong_storefront)
        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary) / "invalid.storekit"
            for index, data in enumerate(cases):
                with self.subTest(index=index):
                    path.write_text(json.dumps(data), encoding="utf-8")
                    with self.assertRaises(ValueError):
                        localtest.storekit_tip_catalog(path)

    def test_app_ui_catalog_contains_exact_trial_lifetime_and_tip_products(self) -> None:
        self.assertEqual(localtest.storekit_billing_ui_catalog(APP_UI_CATALOG_PATH), localtest.APP_UI_PRODUCTS)
        self.assertEqual(len(json.loads(APP_UI_CATALOG_PATH.read_text(encoding="utf-8"))["products"]), 5)

    def test_app_ui_catalog_is_validated_without_being_copied_into_evidence(self) -> None:
        self.assertIn("storekit_billing_ui_catalog(app_ui_catalog_path)", RUNNER_SOURCE)
        self.assertNotIn('"billing_ui_local_test_catalog"', RUNNER_SOURCE)

    def _valid_record(self) -> dict[str, object]:
        ids = [product["product_id"] for product in localtest.TIP_PRODUCTS]
        return {
            "environment": "LOCALTEST",
            "appUIFlowTested": False,
            "workerVerificationTested": False,
            "queriedProducts": [
                {
                    "productID": product["product_id"],
                    "productType": "consumable",
                    "displayPrice": f"${product['display_price_localtest']}",
                }
                for product in localtest.TIP_PRODUCTS
            ],
            "createdTransactions": [
                {
                    "productID": product_id,
                    "productType": "consumable",
                    "state": "purchased",
                    "transactionID": str(index),
                }
                for index, product_id in enumerate(ids, start=1)
            ],
            "allLocalTestTransactions": [
                {"productID": product_id, "state": "purchased"} for product_id in ids
            ],
        }

    def test_transaction_record_requires_all_three_local_consumable_purchases(self) -> None:
        evidence = localtest.verify_tip_localtest_record(self._valid_record(), localtest.TIP_PRODUCTS)
        self.assertEqual(evidence["product_ids"], [product["product_id"] for product in localtest.TIP_PRODUCTS])
        for mutate in (
            lambda record: record.update(environment="APP_STORE_SANDBOX"),
            lambda record: record.update(appUIFlowTested=True),
            lambda record: record.update(workerVerificationTested=True),
            lambda record: record["createdTransactions"][0].update(productType="non-consumable"),
            lambda record: record["createdTransactions"][1].update(state="failed"),
            lambda record: record["allLocalTestTransactions"].pop(),
        ):
            record = self._valid_record()
            mutate(record)
            with self.subTest(record=record), self.assertRaises(ValueError):
                localtest.verify_tip_localtest_record(record, localtest.TIP_PRODUCTS)

    def _valid_app_ui_record(self) -> dict[str, object]:
        return {
            "environment": "LOCALTEST",
            "appUIFlowTested": True,
            "workerVerificationTested": False,
            "workerVerificationConfirmed": False,
            "retryNoticeShown": True,
            "thankYouMessageShown": False,
            "trialTransactionCreatedByAppUI": True,
            "tipTransactionCreatedByAppUI": True,
            "tipProductID": "pleazyng_developer_tip_small",
            "tipOfferTitle": "Small Tip",
            "tipOfferPrice": "$1.99",
            "visibleTipOffers": [
                {"title": "Small Tip", "price": "$1.99"},
                {"title": "Medium Tip", "price": "$4.99"},
                {"title": "Large Tip", "price": "$9.99"},
            ],
            "localTransactions": [
                {"productID": "pleazyng_7_day_trial", "state": "purchased"},
                {"productID": "pleazyng_developer_tip_small", "state": "purchased"},
            ],
        }

    def test_app_ui_record_requires_local_trial_tip_and_unverified_retry_state(self) -> None:
        evidence = localtest.verify_app_ui_localtest_record(
            self._valid_app_ui_record(), "pleazyng_developer_tip_small"
        )
        self.assertTrue(evidence["app_ui_flow_tested"])
        self.assertFalse(evidence["worker_verification_confirmed"])
        for field, value in (
            ("environment", "APP_STORE_SANDBOX"),
            ("appUIFlowTested", False),
            ("workerVerificationConfirmed", True),
            ("retryNoticeShown", False),
            ("thankYouMessageShown", True),
            ("trialTransactionCreatedByAppUI", False),
            ("tipTransactionCreatedByAppUI", False),
        ):
            record = self._valid_app_ui_record()
            record[field] = value
            with self.subTest(field=field), self.assertRaises(ValueError):
                localtest.verify_app_ui_localtest_record(record, "pleazyng_developer_tip_small")
        wrong_product = self._valid_app_ui_record()
        wrong_product["tipProductID"] = "pleazyng_developer_tip_medium"
        with self.assertRaisesRegex(ValueError, "selected product"):
            localtest.verify_app_ui_localtest_record(wrong_product, "pleazyng_developer_tip_small")
        duplicate_transaction = self._valid_app_ui_record()
        duplicate_transaction["localTransactions"].append(
            {"productID": "pleazyng_7_day_trial", "state": "purchased"}
        )
        with self.assertRaisesRegex(ValueError, "trial and selected tip actions"):
            localtest.verify_app_ui_localtest_record(duplicate_transaction, "pleazyng_developer_tip_small")

    def test_app_ui_record_requires_each_local_tip_product(self) -> None:
        for product_id, title, price in (
            ("pleazyng_developer_tip_small", "Small Tip", "$1.99"),
            ("pleazyng_developer_tip_medium", "Medium Tip", "$4.99"),
            ("pleazyng_developer_tip_large", "Large Tip", "$9.99"),
        ):
            with self.subTest(product_id=product_id):
                record = self._valid_app_ui_record()
                record["tipProductID"] = product_id
                record["tipOfferTitle"] = title
                record["tipOfferPrice"] = price
                record["localTransactions"] = [
                    {"productID": "pleazyng_7_day_trial", "state": "purchased"},
                    {"productID": product_id, "state": "purchased"},
                ]
                evidence = localtest.verify_app_ui_localtest_record(record, product_id)
                self.assertEqual(evidence["tip_product_id"], product_id)

    def _valid_lifetime_app_ui_record(self) -> dict[str, object]:
        return {
            "environment": "LOCALTEST",
            "appUIFlowTested": True,
            "workerVerificationTested": False,
            "workerVerificationConfirmed": False,
            "trialTransactionCreatedByAppUI": True,
            "lifetimeUnlockTransactionCreatedByAppUI": True,
            "lifetimeUnlockedInAppUI": True,
            "localTransactions": [
                {"productID": "pleazyng_7_day_trial", "state": "purchased"},
                {"productID": "pleazyng_lifetime_unlock", "state": "purchased"},
            ],
        }

    def test_lifetime_app_ui_record_requires_a_local_unlock_without_worker_claims(self) -> None:
        evidence = localtest.verify_lifetime_app_ui_localtest_record(self._valid_lifetime_app_ui_record())
        self.assertTrue(evidence["lifetime_unlocked_in_app_ui"])
        self.assertFalse(evidence["worker_verification_confirmed"])
        for field, value in (
            ("environment", "APP_STORE_SANDBOX"),
            ("appUIFlowTested", False),
            ("workerVerificationConfirmed", True),
            ("lifetimeUnlockTransactionCreatedByAppUI", False),
            ("lifetimeUnlockedInAppUI", False),
        ):
            record = self._valid_lifetime_app_ui_record()
            record[field] = value
            with self.subTest(field=field), self.assertRaises(ValueError):
                localtest.verify_lifetime_app_ui_localtest_record(record)

    def test_project_bundles_transaction_and_app_ui_tests_with_both_catalogs(self) -> None:
        spec = localtest.project_spec()
        target = spec["targets"]["PleazyngTrialReviewUITests"]
        self.assertEqual(target["type"], "bundle.ui-testing")
        self.assertEqual(target["sources"], [
            {"path": TEST_SOURCE_PATH.name, "buildPhase": "sources"},
            {"path": APP_UI_TEST_SOURCE_PATH.name, "buildPhase": "sources"},
            {"path": CATALOG_PATH.name, "buildPhase": "resources"},
            {"path": APP_UI_CATALOG_PATH.name, "buildPhase": "resources"},
        ])
        self.assertEqual(
            spec["schemes"]["PleazyngTrialReview"]["test"]["targets"],
            ["PleazyngTrialReviewUITests"],
        )
        self.assertIn("buyProduct(identifier:", TEST_SOURCE)
        self.assertIn("Product.products(for:", TEST_SOURCE)
        self.assertIn('attachment.name = "pleazyng-tip-storekit-localtest-record"', TEST_SOURCE)
        self.assertIn("Support Pleazyng", APP_UI_TEST_SOURCE)
        self.assertIn('recordName: "pleazyng-tip-app-ui-localtest-record"', APP_UI_TEST_SOURCE)
        self.assertIn("attachment.name = name", APP_UI_TEST_SOURCE)
        self.assertIn('"pleazyng-tip-medium-app-ui-localtest-record"', APP_UI_TEST_SOURCE)
        self.assertIn('"pleazyng-tip-large-app-ui-localtest-record"', APP_UI_TEST_SOURCE)
        self.assertIn('"pleazyng-lifetime-app-ui-localtest-record"', APP_UI_TEST_SOURCE)
        self.assertIn("XCUIApplication(bundleIdentifier:", APP_UI_TEST_SOURCE)
        self.assertIn("productID: smallTipProductID", APP_UI_TEST_SOURCE)
        self.assertIn(f"final class {localtest.APP_UI_TEST_NAME}:", APP_UI_TEST_SOURCE)
        for method in (
            "testSupportPleazyngShowsTipsAndKeepsLocalTransactionUnverified",
            "testMediumTipPurchaseUsesLocalStoreKit",
            "testLargeTipPurchaseUsesLocalStoreKit",
            "testLifetimeUnlockPurchaseUsesLocalStoreKit",
        ):
            self.assertIn(f"func {method}()", APP_UI_TEST_SOURCE)
        self.assertIn(f'APP_UI_TEST_NAME = "{localtest.APP_UI_TEST_NAME}"', RUNNER_SOURCE)
        self.assertIn('f"-only-testing:PleazyngTrialReviewUITests/{APP_UI_TEST_NAME}"', RUNNER_SOURCE)
        self.assertNotIn("session.buyProduct(identifier:", APP_UI_TEST_SOURCE)

    def test_built_catalogs_must_match_inside_xctest_bundle(self) -> None:
        expected_hash = localtest.sha256_file(CATALOG_PATH)
        app_ui_expected_hash = localtest.sha256_file(APP_UI_CATALOG_PATH)
        with tempfile.TemporaryDirectory() as temporary:
            products = Path(temporary) / "Build" / "Products"
            resource = products / "Debug-iphonesimulator/Runner.app/PlugIns/Review.xctest" / CATALOG_PATH.name
            app_ui_resource = resource.parent / APP_UI_CATALOG_PATH.name
            resource.parent.mkdir(parents=True)
            resource.write_bytes(CATALOG_PATH.read_bytes())
            app_ui_resource.write_bytes(APP_UI_CATALOG_PATH.read_bytes())
            self.assertEqual(localtest.verify_built_catalog(products, CATALOG_PATH.name, expected_hash), resource)
            self.assertEqual(
                localtest.verify_built_catalog(products, APP_UI_CATALOG_PATH.name, app_ui_expected_hash),
                app_ui_resource,
            )
            with self.assertRaisesRegex(ValueError, "does not match"):
                localtest.verify_built_catalog(products, CATALOG_PATH.name, "0" * 64)

    def test_evidence_path_must_be_task_owned_and_cannot_traverse_symlinks(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary) / "task"
            root.mkdir()
            external = Path(temporary) / "outside"
            external.mkdir()
            self.assertEqual(
                localtest.task_owned_output_path(root, root / "signed-simulator-app" / "evidence"),
                root / "signed-simulator-app" / "evidence",
            )
            with self.assertRaisesRegex(ValueError, "inside the owned"):
                localtest.task_owned_output_path(root, external / "evidence")
            (root / "redirect").symlink_to(external, target_is_directory=True)
            with self.assertRaisesRegex(ValueError, "symlinked component"):
                localtest.task_owned_output_path(root, root / "redirect" / "evidence")
            (root / "file").write_text("not a directory", encoding="utf-8")
            with self.assertRaisesRegex(ValueError, "non-directory component"):
                localtest.task_owned_output_path(root, root / "file" / "evidence")

    def test_result_export_requires_each_named_json_attachment(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            result_bundle = root / "result.xcresult"
            result_bundle.mkdir()
            output = root / "evidence"

            def fake_command(arguments, **_kwargs):
                export = Path(arguments[arguments.index("--output-path") + 1])
                export.mkdir(parents=True, exist_ok=True)
                filenames = {
                    localtest.RECORD_ATTACHMENT: "tip-record.json",
                    localtest.APP_UI_RECORD_ATTACHMENT: "tip-app-ui-record.json",
                    localtest.APP_UI_MEDIUM_RECORD_ATTACHMENT: "tip-medium-app-ui-record.json",
                    localtest.APP_UI_LARGE_RECORD_ATTACHMENT: "tip-large-app-ui-record.json",
                    localtest.LIFETIME_APP_UI_RECORD_ATTACHMENT: "lifetime-app-ui-record.json",
                }
                for filename in filenames.values():
                    (export / filename).write_text("{}", encoding="utf-8")
                (export / "manifest.json").write_text(json.dumps([{
                    "attachments": [
                        {
                            "suggestedHumanReadableName": attachment,
                            "exportedFileName": filename,
                        }
                        for attachment, filename in filenames.items()
                    ],
                }]), encoding="utf-8")

            with patch.object(localtest.capture, "command", side_effect=fake_command):
                records = localtest.export_records(result_bundle, output, {
                    localtest.RECORD_ATTACHMENT: "tip-storekit-localtest-record.json",
                    localtest.APP_UI_RECORD_ATTACHMENT: "tip-app-ui-localtest-record.json",
                    localtest.APP_UI_MEDIUM_RECORD_ATTACHMENT: "tip-medium-app-ui-localtest-record.json",
                    localtest.APP_UI_LARGE_RECORD_ATTACHMENT: "tip-large-app-ui-localtest-record.json",
                    localtest.LIFETIME_APP_UI_RECORD_ATTACHMENT: "lifetime-app-ui-localtest-record.json",
                })
                self.assertEqual(records[localtest.RECORD_ATTACHMENT], output / "tip-storekit-localtest-record.json")
                self.assertEqual(
                    records[localtest.APP_UI_RECORD_ATTACHMENT],
                    output / "tip-app-ui-localtest-record.json",
                )
                self.assertEqual(
                    records[localtest.APP_UI_MEDIUM_RECORD_ATTACHMENT],
                    output / "tip-medium-app-ui-localtest-record.json",
                )
                self.assertEqual(
                    records[localtest.APP_UI_LARGE_RECORD_ATTACHMENT],
                    output / "tip-large-app-ui-localtest-record.json",
                )
                self.assertEqual(
                    records[localtest.LIFETIME_APP_UI_RECORD_ATTACHMENT],
                    output / "lifetime-app-ui-localtest-record.json",
                )

    def test_private_billing_workflow_runs_localtest_after_signed_app_build(self) -> None:
        self.assertIn("group: private-apple-builds", WORKFLOW)
        build_index = WORKFLOW.index("- name: Build signed sandbox simulator app")
        test_index = WORKFLOW.index("- name: Run Apple billing catalog and app UI LOCALTEST")
        cleanup_index = WORKFLOW.index("- name: Remove sandbox define and caches")
        self.assertLess(build_index, test_index)
        self.assertLess(test_index, cleanup_index)
        self.assertIn("--source-sha \"$GITHUB_SHA\"", WORKFLOW)
        self.assertIn("--output-dir \"$PLEZYNG_APPLE_TASK_ROOT/signed-simulator-app/apple-tip-localtest\"", WORKFLOW)


if __name__ == "__main__":
    unittest.main()
