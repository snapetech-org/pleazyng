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
WORKFLOW = (ROOT / ".github/workflows/apple-billing-sandbox.yml").read_text(encoding="utf-8")
TEST_SOURCE = TEST_SOURCE_PATH.read_text(encoding="utf-8")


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

    def test_project_bundles_tip_test_source_and_local_catalog_as_resources(self) -> None:
        spec = localtest.project_spec()
        target = spec["targets"]["PleazyngTrialReviewUITests"]
        self.assertEqual(target["type"], "bundle.ui-testing")
        self.assertEqual(target["sources"], [
            {"path": TEST_SOURCE_PATH.name, "buildPhase": "sources"},
            {"path": CATALOG_PATH.name, "buildPhase": "resources"},
        ])
        self.assertEqual(
            spec["schemes"]["PleazyngTrialReview"]["test"]["targets"],
            ["PleazyngTrialReviewUITests"],
        )
        self.assertIn("buyProduct(identifier:", TEST_SOURCE)
        self.assertIn("Product.products(for:", TEST_SOURCE)
        self.assertIn('attachment.name = "pleazyng-tip-storekit-localtest-record"', TEST_SOURCE)

    def test_built_tip_catalog_must_match_inside_xctest_bundle(self) -> None:
        expected_hash = localtest.sha256_file(CATALOG_PATH)
        with tempfile.TemporaryDirectory() as temporary:
            products = Path(temporary) / "Build" / "Products"
            resource = products / "Debug-iphonesimulator/Runner.app/PlugIns/Review.xctest" / CATALOG_PATH.name
            resource.parent.mkdir(parents=True)
            resource.write_bytes(CATALOG_PATH.read_bytes())
            self.assertEqual(localtest.verify_built_catalog(products, expected_hash), resource)
            with self.assertRaisesRegex(ValueError, "does not match"):
                localtest.verify_built_catalog(products, "0" * 64)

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

    def test_result_export_requires_the_named_json_attachment(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            result_bundle = root / "result.xcresult"
            result_bundle.mkdir()
            output = root / "evidence"

            def fake_command(arguments, **_kwargs):
                export = Path(arguments[arguments.index("--output-path") + 1])
                export.mkdir(parents=True, exist_ok=True)
                filename = "tip-record.json"
                (export / filename).write_text("{}", encoding="utf-8")
                (export / "manifest.json").write_text(json.dumps([{
                    "attachments": [{
                        "suggestedHumanReadableName": localtest.RECORD_ATTACHMENT,
                        "exportedFileName": filename,
                    }],
                }]), encoding="utf-8")

            with patch.object(localtest.capture, "command", side_effect=fake_command):
                self.assertEqual(
                    localtest.export_tip_record(result_bundle, output),
                    output / "tip-storekit-localtest-record.json",
                )

    def test_private_billing_workflow_runs_localtest_after_signed_app_build(self) -> None:
        self.assertIn("group: private-apple-builds", WORKFLOW)
        build_index = WORKFLOW.index("- name: Build signed sandbox simulator app")
        test_index = WORKFLOW.index("- name: Run Apple tip StoreKitTest LOCALTEST")
        cleanup_index = WORKFLOW.index("- name: Remove sandbox define and caches")
        self.assertLess(build_index, test_index)
        self.assertLess(test_index, cleanup_index)
        self.assertIn("--source-sha \"$GITHUB_SHA\"", WORKFLOW)
        self.assertIn("--output-dir \"$PLEZYNG_APPLE_TASK_ROOT/signed-simulator-app/apple-tip-localtest\"", WORKFLOW)


if __name__ == "__main__":
    unittest.main()
