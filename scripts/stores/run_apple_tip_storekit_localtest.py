#!/usr/bin/env python3
"""Run the Apple developer-tip catalog and transaction checks in StoreKitTest LOCALTEST."""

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
TIP_PRODUCTS = [
    {"product_id": "pleazyng_developer_tip_small", "type": "Consumable", "display_price_localtest": "1.99"},
    {"product_id": "pleazyng_developer_tip_medium", "type": "Consumable", "display_price_localtest": "4.99"},
    {"product_id": "pleazyng_developer_tip_large", "type": "Consumable", "display_price_localtest": "9.99"},
]
RECORD_ATTACHMENT = "pleazyng-tip-storekit-localtest-record"
TEST_NAME = "PleazyngAppleTipLocalTestUITests/testAllThreeConsumableTipsUseLocalStoreKit"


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
                    {"path": CATALOG_PATH.name, "buildPhase": "resources"},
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


def verify_built_catalog(products: Path, expected_sha256: str) -> Path:
    products = products.resolve(strict=True)
    matches = [
        path for path in products.rglob(CATALOG_PATH.name)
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


def export_tip_record(result_bundle: Path, output: Path) -> Path:
    export_dir = output / "xcresult-attachments"
    export_dir.mkdir(parents=True, exist_ok=True)
    capture.command(
        ["xcrun", "xcresulttool", "export", "attachments", "--path", str(result_bundle), "--output-path", str(export_dir)],
        timeout=240,
    )
    manifest_path = export_dir / "manifest.json"
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    attachments = [item for test in manifest for item in test.get("attachments", [])]
    matches = [
        item for item in attachments
        if capture._attachment_name_matches(str(item.get("suggestedHumanReadableName", "")), RECORD_ATTACHMENT)
    ]
    if len(matches) != 1:
        raise RuntimeError(f"Expected exactly one Apple tip LOCALTEST record attachment; found {len(matches)}")
    name = matches[0].get("exportedFileName", "")
    if not name or Path(name).name != name:
        raise ValueError("XCTest returned an unsafe Apple tip record attachment path")
    source = export_dir / name
    if not source.is_file():
        raise FileNotFoundError("XCTest Apple tip LOCALTEST record attachment is missing")
    destination = output / "tip-storekit-localtest-record.json"
    shutil.copyfile(source, destination)
    return destination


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
    catalog = storekit_tip_catalog(catalog_path)
    if test_source.is_symlink() or not test_source.is_file():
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
    shutil.copyfile(catalog_path, runner_root / CATALOG_PATH.name)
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
        built_catalog = verify_built_catalog(products, sha256_file(catalog_path))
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
        ]
        result = capture.run_logged_command(test_command, test_log, timeout=1800)
        capture.capture_simulator_storekit_logs(device["udid"], output)
        if result.returncode != 0:
            raise RuntimeError(f"Apple tip StoreKitTest LOCALTEST failed ({result.returncode})")
        record_path = export_tip_record(result_bundle, output)
        record = json.loads(record_path.read_text(encoding="utf-8"))
        transaction_evidence = verify_tip_localtest_record(record, catalog)
        provenance = {
            "schema_version": 1,
            "environment": "LOCALTEST",
            "qualification": (
                "This evidence covers the configured Apple tip catalog, StoreKit product lookup, and local transaction "
                "creation on an iOS Simulator. It does not qualify app UI purchases, App Store Sandbox server "
                "transactions, Worker verification, or cross-device restore."
            ),
            "product_source_sha": source_sha,
            "workflow_run_id": args.run_id,
            "workflow_run_attempt": args.attempt,
            "product_bundle_id": capture.BUNDLE_ID,
            "product_app_bundle_sha256": app_hash,
            "product_build_receipt_sha256": sha256_file(build_receipt_path),
            "tip_storekit_configuration_sha256": sha256_file(catalog_path),
            "tip_ui_test_source_sha256": sha256_file(test_source),
            "tip_local_test_catalog": catalog,
            "simulator": device,
            "simulator_app_install": installed,
            "built_tip_catalog_path": str(built_catalog.relative_to(products)),
            "test_result_bundle": result_bundle.name,
            "test_log_sha256": sha256_file(test_log),
            "test_build_log_sha256": sha256_file(build_log),
            "transaction_evidence": transaction_evidence,
            "record_attachment": record_path.name,
            "record_attachment_sha256": sha256_file(record_path),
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
