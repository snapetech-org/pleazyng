#!/usr/bin/env python3
"""Run Apple billing catalog and app UI checks through StoreKitTest LOCALTEST."""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import shutil
import subprocess
import sys
from pathlib import Path
from typing import Any

sys.path.insert(0, str(Path(__file__).resolve().parent))
import capture_apple_trial_storekit as capture


CATALOG_PATH = Path("scripts/stores/apple/pleazyng-tips-localtest.storekit")
TEST_SOURCE_PATH = Path("scripts/stores/apple/PleazyngAppleTipLocalTestUITests.swift")
APP_UI_CATALOG_PATH = Path("scripts/stores/apple/pleazyng-billing-ui-localtest.storekit")
APP_UI_TEST_SOURCE_PATH = Path("scripts/stores/apple/PleazyngAppleTipAppUIFlowLocalTestUITests.swift")
TIP_PRODUCTS = [
    {"product_id": "pleazyng_developer_tip_small", "type": "Consumable", "display_price_localtest": "1.99"},
    {"product_id": "pleazyng_developer_tip_medium", "type": "Consumable", "display_price_localtest": "4.99"},
    {"product_id": "pleazyng_developer_tip_large", "type": "Consumable", "display_price_localtest": "9.99"},
]
APP_UI_PRODUCTS = [
    {"product_id": "pleazyng_7_day_trial", "type": "NonConsumable", "display_price_localtest": "0.00"},
    {"product_id": "pleazyng_lifetime_unlock", "type": "NonConsumable", "display_price_localtest": "2.99"},
    *TIP_PRODUCTS,
]
RECORD_ATTACHMENT = "pleazyng-tip-storekit-localtest-record"
APP_UI_RECORD_ATTACHMENT = "pleazyng-tip-app-ui-localtest-record"
APP_UI_MEDIUM_RECORD_ATTACHMENT = "pleazyng-tip-medium-app-ui-localtest-record"
APP_UI_LARGE_RECORD_ATTACHMENT = "pleazyng-tip-large-app-ui-localtest-record"
LIFETIME_APP_UI_RECORD_ATTACHMENT = "pleazyng-lifetime-app-ui-localtest-record"
TEST_NAME = "PleazyngAppleTipLocalTestUITests/testAllThreeConsumableTipsUseLocalStoreKit"
APP_UI_TEST_NAME = "TipAppUILocalTestUITests"


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def storekit_tip_catalog(path: Path) -> list[dict[str, str]]:
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, UnicodeError, json.JSONDecodeError) as error:
        raise ValueError("Apple tip LOCALTEST catalog is unreadable JSON") from error
    products = data.get("products") if isinstance(data, dict) else None
    if not isinstance(products, list):
        raise ValueError("Apple tip LOCALTEST catalog must contain a products array")
    normalized = [
        {
            "product_id": item.get("productID"),
            "type": item.get("type"),
            "display_price_localtest": item.get("displayPrice"),
        }
        for item in products if isinstance(item, dict)
    ]
    if len(normalized) != len(products) or normalized != TIP_PRODUCTS:
        raise ValueError(f"Apple tip LOCALTEST catalog must exactly match the three consumable tip SKUs: {normalized!r}")
    settings = data.get("settings", {})
    if settings.get("_storefront") != "USA" or settings.get("_locale") != "en_US":
        raise ValueError("Apple tip LOCALTEST catalog must use the USA storefront and en_US locale")
    return normalized


def storekit_billing_ui_catalog(path: Path) -> list[dict[str, str]]:
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, UnicodeError, json.JSONDecodeError) as error:
        raise ValueError("Apple billing app UI LOCALTEST catalog is unreadable JSON") from error
    products = data.get("products") if isinstance(data, dict) else None
    if not isinstance(products, list):
        raise ValueError("Apple billing app UI LOCALTEST catalog must contain a products array")
    normalized = [
        {
            "product_id": item.get("productID"),
            "type": item.get("type"),
            "display_price_localtest": item.get("displayPrice"),
        }
        for item in products if isinstance(item, dict)
    ]
    if len(normalized) != len(products) or normalized != APP_UI_PRODUCTS:
        raise ValueError("Apple billing app UI LOCALTEST catalog must exactly match its five pinned products")
    settings = data.get("settings", {})
    if settings.get("_storefront") != "USA" or settings.get("_locale") != "en_US":
        raise ValueError("Apple billing app UI LOCALTEST catalog must use the USA storefront and en_US locale")
    return normalized


def verify_tip_localtest_record(record: dict[str, Any], catalog: list[dict[str, str]]) -> dict[str, Any]:
    if record.get("environment") != "LOCALTEST":
        raise ValueError("Tip transaction evidence is not labeled LOCALTEST")
    if record.get("appUIFlowTested") is not False or record.get("workerVerificationTested") is not False:
        raise ValueError("Local StoreKit tip evidence must not claim app UI or Worker verification")
    queried = record.get("queriedProducts")
    if not isinstance(queried, list) or len(queried) != len(catalog):
        raise ValueError("StoreKit did not record all three queried tip products")
    expected_queries = [
        {
            "productID": product["product_id"],
            "productType": "consumable",
            "displayPrice": f"${product['display_price_localtest']}",
        }
        for product in catalog
    ]
    if queried != expected_queries:
        raise ValueError(f"Queried Apple LOCALTEST tip products differ from the pinned catalog: {queried!r}")
    transactions = record.get("createdTransactions")
    if not isinstance(transactions, list) or len(transactions) != len(catalog):
        raise ValueError("StoreKit did not record exactly one created transaction per tip")
    expected_ids = [product["product_id"] for product in catalog]
    if [item.get("productID") for item in transactions if isinstance(item, dict)] != expected_ids:
        raise ValueError("LOCALTEST transactions do not cover the three tip IDs in catalog order")
    if any(
        not isinstance(item, dict)
        or item.get("productType") != "consumable"
        or item.get("state") != "purchased"
        or not isinstance(item.get("transactionID"), str)
        or not item["transactionID"].isdigit()
        for item in transactions
    ):
        raise ValueError("An Apple LOCALTEST tip transaction is not a completed consumable purchase")
    history = record.get("allLocalTestTransactions")
    if not isinstance(history, list) or len(history) != len(catalog):
        raise ValueError("StoreKit history does not contain exactly the three local tip transactions")
    if {item.get("productID") for item in history if isinstance(item, dict)} != set(expected_ids):
        raise ValueError("StoreKit history does not match all three configured tip IDs")
    if any(not isinstance(item, dict) or item.get("state") != "purchased" for item in history):
        raise ValueError("StoreKit history contains a tip transaction that is not purchased")
    return {
        "environment": "LOCALTEST",
        "product_ids": expected_ids,
        "queried_products": queried,
        "created_transactions": transactions,
        "app_ui_flow_tested": False,
        "worker_verification_tested": False,
    }


def verify_app_ui_localtest_record(record: dict[str, Any], expected_tip_product_id: str) -> dict[str, Any]:
    if record.get("environment") != "LOCALTEST":
        raise ValueError("Apple app UI evidence is not labeled LOCALTEST")
    if record.get("appUIFlowTested") is not True:
        raise ValueError("Apple app UI evidence does not confirm the real app flow")
    if record.get("workerVerificationTested") is not False:
        raise ValueError("Apple app UI evidence must not claim successful Worker verification")
    if record.get("workerVerificationConfirmed") is not False:
        raise ValueError("An Xcode-local transaction must not be reported as Worker-confirmed")
    if record.get("retryNoticeShown") is not True or record.get("thankYouMessageShown") is not False:
        raise ValueError("The app must leave the local tip unverified and show its retry notice")
    if record.get("trialTransactionCreatedByAppUI") is not True:
        raise ValueError("The app UI did not create its local trial transaction")
    if record.get("tipTransactionCreatedByAppUI") is not True:
        raise ValueError("The app UI did not create its local tip transaction")
    if record.get("tipProductID") != expected_tip_product_id:
        raise ValueError("The app UI local tip transaction does not match its selected product")
    expected_offers = {
        "pleazyng_developer_tip_small": ("Small Tip", "$1.99"),
        "pleazyng_developer_tip_medium": ("Medium Tip", "$4.99"),
        "pleazyng_developer_tip_large": ("Large Tip", "$9.99"),
    }
    offer = expected_offers.get(expected_tip_product_id)
    if offer is None or (record.get("tipOfferTitle"), record.get("tipOfferPrice")) != offer:
        raise ValueError("App UI evidence does not match the selected tip catalog offer")
    visible = record.get("visibleTipOffers")
    expected_visible = [
        {"title": "Small Tip", "price": "$1.99"},
        {"title": "Medium Tip", "price": "$4.99"},
        {"title": "Large Tip", "price": "$9.99"},
    ]
    if visible != expected_visible:
        raise ValueError("App UI evidence does not show all three pinned tip offers")
    transactions = record.get("localTransactions")
    expected_ids = {"pleazyng_7_day_trial", expected_tip_product_id}
    if (
        not isinstance(transactions, list)
        or len(transactions) != len(expected_ids)
        or {item.get("productID") for item in transactions if isinstance(item, dict)} != expected_ids
    ):
        raise ValueError("App UI local transactions do not match the real trial and selected tip actions")
    if any(not isinstance(item, dict) or item.get("state") != "purchased" for item in transactions):
        raise ValueError("An app UI local transaction is not in the purchased state")
    return {
        "environment": "LOCALTEST",
        "app_ui_flow_tested": True,
        "visible_tip_offers": visible,
        "local_transactions": transactions,
        "tip_product_id": expected_tip_product_id,
        "worker_verification_confirmed": False,
        "retry_notice_shown": True,
    }


def verify_lifetime_app_ui_localtest_record(record: dict[str, Any]) -> dict[str, Any]:
    if record.get("environment") != "LOCALTEST":
        raise ValueError("Apple lifetime app UI evidence is not labeled LOCALTEST")
    if record.get("appUIFlowTested") is not True:
        raise ValueError("Apple lifetime app UI evidence does not confirm the real app flow")
    if record.get("workerVerificationTested") is not False:
        raise ValueError("Apple lifetime app UI evidence must not claim Worker verification")
    if record.get("workerVerificationConfirmed") is not False:
        raise ValueError("An Xcode-local lifetime transaction must not be reported as Worker-confirmed")
    if record.get("trialTransactionCreatedByAppUI") is not True:
        raise ValueError("The app UI did not create its local trial transaction")
    if record.get("lifetimeUnlockTransactionCreatedByAppUI") is not True:
        raise ValueError("The app UI did not create its local lifetime transaction")
    if record.get("lifetimeUnlockedInAppUI") is not True:
        raise ValueError("The local lifetime purchase did not unlock the app")
    transactions = record.get("localTransactions")
    expected_ids = {"pleazyng_7_day_trial", "pleazyng_lifetime_unlock"}
    if (
        not isinstance(transactions, list)
        or len(transactions) != len(expected_ids)
        or {item.get("productID") for item in transactions if isinstance(item, dict)} != expected_ids
    ):
        raise ValueError("App UI local transactions do not match the trial and lifetime purchase actions")
    if any(not isinstance(item, dict) or item.get("state") != "purchased" for item in transactions):
        raise ValueError("An app UI local lifetime transaction is not in the purchased state")
    return {
        "environment": "LOCALTEST",
        "app_ui_flow_tested": True,
        "lifetime_unlocked_in_app_ui": True,
        "local_transactions": transactions,
        "worker_verification_confirmed": False,
    }


def project_spec() -> dict[str, Any]:
    return {
        "name": "PleazyngTrialReview",
        "options": {
            "bundleIdPrefix": "org.snapetech.pleazyng.localtest",
            "xcodeVersion": "26.5",
            "deploymentTarget": {"iOS": "17.0"},
        },
        "targets": {
            "PleazyngTrialReviewUITests": {
                "type": "bundle.ui-testing",
                "platform": "iOS",
                "sources": [
                    {"path": TEST_SOURCE_PATH.name, "buildPhase": "sources"},
                    {"path": APP_UI_TEST_SOURCE_PATH.name, "buildPhase": "sources"},
                    {"path": CATALOG_PATH.name, "buildPhase": "resources"},
                    {"path": APP_UI_CATALOG_PATH.name, "buildPhase": "resources"},
                ],
                "settings": {
                    "base": {
                        "PRODUCT_BUNDLE_IDENTIFIER": "org.snapetech.pleazyng.localtest.tip-tests",
                        "GENERATE_INFOPLIST_FILE": "YES",
                        "SWIFT_VERSION": "5.0",
                        "CODE_SIGN_STYLE": "Automatic",
                    },
                },
            },
        },
        "schemes": {
            "PleazyngTrialReview": {
                "build": {"targets": {"PleazyngTrialReviewUITests": ["test"]}},
                "test": {
                    "targets": ["PleazyngTrialReviewUITests"],
                    "captureScreenshotsAutomatically": False,
                    "deleteScreenshotsWhenEachTestSucceeds": True,
                },
            },
        },
    }


def verify_built_catalog(products: Path, catalog_name: str, expected_sha256: str) -> Path:
    products = products.resolve(strict=True)
    matches = [
        path for path in products.rglob(catalog_name)
        if path.parent.suffix == ".xctest" and path.is_file() and not path.is_symlink()
    ]
    if len(matches) != 1:
        raise ValueError(f"Expected one regular tip StoreKit catalog in the XCTest bundle; found {len(matches)}")
    if sha256_file(matches[0]) != expected_sha256:
        raise ValueError("Built XCTest tip catalog does not match the pinned LOCALTEST source")
    return matches[0]


def task_owned_output_path(task_root: Path, requested: Path) -> Path:
    """Reject output paths outside owned scratch or traversing existing symlinks."""
    root = task_root.resolve(strict=True)
    raw_output = Path(os.path.abspath(requested))
    try:
        relative = raw_output.relative_to(root)
    except ValueError as error:
        raise ValueError("Apple tip LOCALTEST evidence must remain inside the owned Apple task scratch") from error
    current = root
    for component in relative.parts:
        current = current / component
        if current.is_symlink():
            raise ValueError("Apple tip LOCALTEST evidence path contains a symlinked component")
        if current.exists() and not current.is_dir():
            raise ValueError("Apple tip LOCALTEST evidence path contains a non-directory component")
    if raw_output.exists():
        raise ValueError("Refusing to overwrite existing Apple tip LOCALTEST evidence")
    return raw_output


def export_records(result_bundle: Path, output: Path, requested: dict[str, str]) -> dict[str, Path]:
    export_dir = output / "xcresult-attachments"
    export_dir.mkdir(parents=True, exist_ok=True)
    capture.command(
        ["xcrun", "xcresulttool", "export", "attachments", "--path", str(result_bundle), "--output-path", str(export_dir)],
        timeout=240,
    )
    manifest_path = export_dir / "manifest.json"
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    attachments = [item for test in manifest for item in test.get("attachments", [])]
    records: dict[str, Path] = {}
    for attachment_name, filename in requested.items():
        matches = [
            item for item in attachments
            if capture._attachment_name_matches(
                str(item.get("suggestedHumanReadableName", "")),
                attachment_name,
            )
        ]
        if len(matches) != 1:
            raise RuntimeError(
                f"Expected exactly one Apple LOCALTEST record attachment {attachment_name}; found {len(matches)}"
            )
        name = matches[0].get("exportedFileName", "")
        if not name or Path(name).name != name:
            raise ValueError("XCTest returned an unsafe Apple LOCALTEST record attachment path")
        source = export_dir / name
        if not source.is_file():
            raise FileNotFoundError(f"XCTest Apple LOCALTEST record attachment {attachment_name} is missing")
        destination = output / filename
        shutil.copyfile(source, destination)
        records[attachment_name] = destination
    return records


def run_localtest(args: argparse.Namespace) -> None:
    if args.app.is_symlink() or args.build_receipt.is_symlink() or args.task_root.is_symlink():
        raise ValueError("Apple tip LOCALTEST app, receipt, and task root must not be redirected through symlinks")
    app = args.app.resolve(strict=True)
    build_receipt_path = args.build_receipt.resolve(strict=True)
    task_root = args.task_root.resolve(strict=True)
    if not app.is_relative_to(task_root) or not build_receipt_path.is_relative_to(task_root):
        raise ValueError("The signed app and build receipt must remain inside the owned Apple task scratch")
    catalog_path = args.capture_tools_root.resolve(strict=True) / CATALOG_PATH
    test_source = args.capture_tools_root.resolve(strict=True) / TEST_SOURCE_PATH
    app_ui_catalog_path = args.capture_tools_root.resolve(strict=True) / APP_UI_CATALOG_PATH
    app_ui_test_source = args.capture_tools_root.resolve(strict=True) / APP_UI_TEST_SOURCE_PATH
    catalog = storekit_tip_catalog(catalog_path)
    # Retain only the configuration hash in provenance; the catalog contents
    # are validated here but are not persisted with the test evidence.
    storekit_billing_ui_catalog(app_ui_catalog_path)
    if any(path.is_symlink() or not path.is_file() for path in (test_source, app_ui_test_source)):
        raise ValueError("Apple tip LOCALTEST XCTest source is missing or redirected")
    build_receipt = json.loads(build_receipt_path.read_text(encoding="utf-8"))
    source_sha = args.source_sha
    if build_receipt.get("source_sha") != source_sha:
        raise ValueError("Signed Apple billing app receipt does not match the selected source SHA")
    if build_receipt.get("workflow_run_id") != args.run_id:
        raise ValueError("Signed Apple billing app receipt does not match this workflow run")
    if (build_receipt.get("bundle_id"), capture.bundle_info(app).get("bundle_id")) != (
        capture.BUNDLE_ID, capture.BUNDLE_ID
    ):
        raise ValueError("Signed Apple billing app bundle identity is invalid")
    app_hash = capture.sha256_tree(app)
    app_identity = capture.bundle_info(app)
    app_signature = capture.codesign_identity(app)
    if app_signature.get("status") == "unsigned" or not app_signature.get("Identifier"):
        raise ValueError("Apple tip LOCALTEST requires the signed billing Simulator app from this workflow")

    output = task_owned_output_path(task_root, args.output_dir)
    output.mkdir(parents=True, exist_ok=True)
    runner_root = task_root / "apple-tip-localtest-runner"
    if runner_root.exists() or runner_root.is_symlink():
        raise ValueError("Refusing to reuse an existing Apple tip local-test project path")
    runner_root.mkdir(mode=0o700)
    shutil.copyfile(test_source, runner_root / TEST_SOURCE_PATH.name)
    shutil.copyfile(app_ui_test_source, runner_root / APP_UI_TEST_SOURCE_PATH.name)
    shutil.copyfile(catalog_path, runner_root / CATALOG_PATH.name)
    shutil.copyfile(app_ui_catalog_path, runner_root / APP_UI_CATALOG_PATH.name)
    spec_path = runner_root / "project.json"
    capture.write_json(spec_path, project_spec())
    capture.command(["xcodegen", "generate", "--spec", str(spec_path), "--project", str(runner_root)], timeout=180)
    project = runner_root / "PleazyngTrialReview.xcodeproj"

    device = capture.create_storekit_simulator("default", args.run_id, args.attempt, diagnostic_dir=output)
    result_bundle = output / "apple-tip-localtest.xcresult"
    derived_data = runner_root / "derived-data"
    build_log = output / "apple-tip-localtest-build.log"
    test_log = output / "apple-tip-localtest-run.log"
    try:
        build = capture.run_logged_command([
            "xcodebuild", "build-for-testing",
            "-project", str(project),
            "-scheme", "PleazyngTrialReview",
            "-destination", f"platform=iOS Simulator,id={device['udid']}",
            "-derivedDataPath", str(derived_data),
            "-parallel-testing-enabled", "NO",
        ], build_log, timeout=900)
        if build.returncode != 0:
            raise RuntimeError(f"Apple tip LOCALTEST XCTest build failed ({build.returncode})")
        products = derived_data / "Build" / "Products"
        built_catalog = verify_built_catalog(products, CATALOG_PATH.name, sha256_file(catalog_path))
        built_app_ui_catalog = verify_built_catalog(
            products,
            APP_UI_CATALOG_PATH.name,
            sha256_file(app_ui_catalog_path),
        )
        xctestruns = list(products.glob("*.xctestrun"))
        if len(xctestruns) != 1:
            raise ValueError(f"Expected exactly one Apple tip XCTest plan; found {len(xctestruns)}")
        capture.stage_verified_app_for_xctestrun(
            xctestrun=xctestruns[0],
            built_products=products,
            app=app,
            expected_identity=app_identity,
            expected_sha256=app_hash,
            evidence_dir=output,
            evidence_prefix="pleazyng-apple-tip-localtest",
        )
        ready = capture.ensure_simulator_ready_after_xctest_build(device, output)
        if ready.get("device_state_after_bootstatus") != "Booted":
            raise RuntimeError("Apple tip LOCALTEST simulator did not reach the booted state")
        installed = capture.install_verified_app_on_simulator(
            device_id=device["udid"],
            app=products / "Debug-iphonesimulator" / "Pleazyng.app",
            expected_identity=app_identity,
            expected_sha256=app_hash,
            diagnostic_dir=output,
        )
        test_command = [
            "xcodebuild", "test-without-building",
            "-project", str(project),
            "-scheme", "PleazyngTrialReview",
            "-destination", f"platform=iOS Simulator,id={device['udid']}",
            "-derivedDataPath", str(derived_data),
            "-resultBundlePath", str(result_bundle),
            "-parallel-testing-enabled", "NO",
            "-testLanguage", "en",
            "-testRegion", "US",
            f"-only-testing:PleazyngTrialReviewUITests/{TEST_NAME}",
            f"-only-testing:PleazyngTrialReviewUITests/{APP_UI_TEST_NAME}",
        ]
        result = capture.run_logged_command(test_command, test_log, timeout=1800)
        capture.capture_simulator_storekit_logs(device["udid"], output)
        if result.returncode != 0:
            raise RuntimeError(f"Apple tip StoreKitTest LOCALTEST failed ({result.returncode})")
        record_paths = export_records(
            result_bundle,
            output,
            {
                RECORD_ATTACHMENT: "tip-storekit-localtest-record.json",
                APP_UI_RECORD_ATTACHMENT: "tip-app-ui-localtest-record.json",
                APP_UI_MEDIUM_RECORD_ATTACHMENT: "tip-medium-app-ui-localtest-record.json",
                APP_UI_LARGE_RECORD_ATTACHMENT: "tip-large-app-ui-localtest-record.json",
                LIFETIME_APP_UI_RECORD_ATTACHMENT: "lifetime-app-ui-localtest-record.json",
            },
        )
        record_path = record_paths[RECORD_ATTACHMENT]
        record = json.loads(record_path.read_text(encoding="utf-8"))
        transaction_evidence = verify_tip_localtest_record(record, catalog)
        tip_ui_records = {
            "pleazyng_developer_tip_small": json.loads(
                record_paths[APP_UI_RECORD_ATTACHMENT].read_text(encoding="utf-8")
            ),
            "pleazyng_developer_tip_medium": json.loads(
                record_paths[APP_UI_MEDIUM_RECORD_ATTACHMENT].read_text(encoding="utf-8")
            ),
            "pleazyng_developer_tip_large": json.loads(
                record_paths[APP_UI_LARGE_RECORD_ATTACHMENT].read_text(encoding="utf-8")
            ),
        }
        tip_ui_evidence = {
            product_id: verify_app_ui_localtest_record(app_ui_record, product_id)
            for product_id, app_ui_record in tip_ui_records.items()
        }
        lifetime_app_ui_record_path = record_paths[LIFETIME_APP_UI_RECORD_ATTACHMENT]
        lifetime_app_ui_record = json.loads(lifetime_app_ui_record_path.read_text(encoding="utf-8"))
        lifetime_app_ui_evidence = verify_lifetime_app_ui_localtest_record(lifetime_app_ui_record)
        provenance = {
            "schema_version": 1,
            "environment": "LOCALTEST",
            "qualification": (
                "This evidence covers three Apple tip products through StoreKit lookup and local transaction creation, "
                "plus actual app UI purchases for the trial, lifetime unlock, and each tip. Xcode-local transactions "
                "do not qualify App Store Sandbox server transactions, Worker verification, or cross-device restore."
            ),
            "product_source_sha": source_sha,
            "workflow_run_id": args.run_id,
            "workflow_run_attempt": args.attempt,
            "product_bundle_id": capture.BUNDLE_ID,
            "product_app_bundle_sha256": app_hash,
            "product_build_receipt_sha256": sha256_file(build_receipt_path),
            "tip_storekit_configuration_sha256": sha256_file(catalog_path),
            "billing_ui_storekit_configuration_sha256": sha256_file(app_ui_catalog_path),
            "tip_ui_test_source_sha256": sha256_file(test_source),
            "app_ui_test_source_sha256": sha256_file(app_ui_test_source),
            "tip_local_test_catalog": catalog,
            "simulator": device,
            "simulator_app_install": installed,
            "built_tip_catalog_path": str(built_catalog.relative_to(products)),
            "built_billing_ui_catalog_path": str(built_app_ui_catalog.relative_to(products)),
            "test_result_bundle": result_bundle.name,
            "test_log_sha256": sha256_file(test_log),
            "test_build_log_sha256": sha256_file(build_log),
            "transaction_evidence": transaction_evidence,
            "tip_app_ui_evidence": tip_ui_evidence,
            "lifetime_app_ui_evidence": lifetime_app_ui_evidence,
            "record_attachment": record_path.name,
            "record_attachment_sha256": sha256_file(record_path),
            "app_ui_record_attachments": {
                name: {
                    "file": path.name,
                    "sha256": sha256_file(path),
                }
                for name, path in record_paths.items()
                if name != RECORD_ATTACHMENT
            },
        }
        capture.write_json(output / "apple-tip-localtest-provenance.json", provenance)
    except Exception as error:
        capture.write_json(output / "apple-tip-localtest-failure.json", {
            "environment": "LOCALTEST",
            "product_source_sha": source_sha,
            "workflow_run_id": args.run_id,
            "error": f"{type(error).__name__}: {error}",
        })
        raise
    finally:
        try:
            capture.capture_tools.cleanup_simulator(device)
        except (OSError, RuntimeError, subprocess.CalledProcessError, subprocess.TimeoutExpired) as error:
            capture.write_json(output / "simulator-cleanup-error.json", {"error": f"{type(error).__name__}: {error}"})
            raise


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--app", required=True, type=Path)
    parser.add_argument("--build-receipt", required=True, type=Path)
    parser.add_argument("--task-root", required=True, type=Path)
    parser.add_argument("--output-dir", required=True, type=Path)
    parser.add_argument("--capture-tools-root", required=True, type=Path)
    parser.add_argument("--source-sha", required=True)
    parser.add_argument("--run-id", required=True)
    parser.add_argument("--attempt", required=True)
    args = parser.parse_args()
    if len(args.source_sha) != 40 or any(character not in "0123456789abcdef" for character in args.source_sha):
        parser.error("--source-sha must be a 40-character lowercase Git SHA")
    if not args.run_id.isdecimal() or not args.attempt.isdecimal() or int(args.run_id) < 1 or int(args.attempt) < 1:
        parser.error("--run-id and --attempt must be positive decimal GitHub Actions identifiers")
    try:
        run_localtest(args)
    except (OSError, RuntimeError, ValueError, subprocess.CalledProcessError, subprocess.TimeoutExpired) as error:
        print(f"Apple tip LOCALTEST stopped: {error}", file=sys.stderr)
        return 1
    print(f"Apple tip LOCALTEST evidence: {args.output_dir / 'apple-tip-localtest-provenance.json'}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
