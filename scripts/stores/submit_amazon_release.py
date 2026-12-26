#!/usr/bin/env python3
"""Submit verified Fire TV, Fire tablet, and Automotive APKs to Amazon."""
from __future__ import annotations

import argparse
import hashlib
import http.client
import json
import os
from pathlib import Path
import re
import sys
import time
from urllib.parse import quote, urlencode

STORE = "developer.amazon.com"
LARGE_APK_BYTES = 300_000_000
# Amazon's Fire TV tab contains a nested Vega subgroup: 106 current entries
# are 102 Android Fire TV models plus 4 Vega OS models.
EXPECTED_AMAZON_MODEL_COUNTS = {"firetv": 102, "tablet": 40, "automotive": 2, "vega": 4}


class AmazonError(RuntimeError):
    def __init__(self, operation, status, result):
        self.status = status
        errors = result.get("errors") if isinstance(result, dict) else None
        codes = [item.get("errorCode") for item in errors or [] if isinstance(item, dict)]
        codes = [code for code in codes if isinstance(code, str) and re.fullmatch(r"[\w.-]{1,100}", code)]
        self.codes = tuple(codes)
        super().__init__(f"Amazon {operation} returned HTTP {status}" + (f" ({', '.join(codes)})" if codes else ""))


def request(host, method, path, *, token=None, payload=None, apk=None, etag=None):
    headers = {"Accept": "application/json"}
    if token:
        headers["Authorization"] = f"Bearer {token}"
    if etag:
        headers["If-Match"] = etag
    body = None
    if payload is not None:
        body = json.dumps(payload).encode()
        headers["Content-Type"] = "application/json"
    elif method == "POST" and apk is None:
        headers["Content-Type"] = "application/x-www-form-urlencoded"
    connection = http.client.HTTPSConnection(host, timeout=600)
    try:
        if apk is None:
            connection.request(method, path, body=body, headers=headers)
        else:
            headers.update({"Content-Type": "application/vnd.android.package-archive", "fileName": apk.name})
            with apk.open("rb") as stream:
                headers["Content-Length"] = str(os.fstat(stream.fileno()).st_size)
                connection.request(method, path, body=stream, headers=headers)
        response = connection.getresponse()
        encoded = response.read(2_000_001)
        if len(encoded) > 2_000_000:
            raise RuntimeError("Amazon response exceeded the expected size")
        try:
            result = json.loads(encoded) if encoded else None
        except (ValueError, UnicodeError):
            if 200 <= response.status < 300:
                raise RuntimeError("Amazon returned an invalid JSON response") from None
            result = None
        return response.status, result, response.getheader("ETag")
    finally:
        connection.close()


def require_etag(etag):
    if not etag:
        raise RuntimeError("Amazon did not return the required ETag")
    return etag


class Appstore:
    def __init__(self, app_id, client_id, client_secret):
        if not re.fullmatch(r"amzn1\.devportal\.mobileapp\.[0-9a-f]{32}", app_id):
            raise ValueError("Configure the Amazon Developer Console App ID")
        if not client_id or not client_secret:
            raise ValueError("Configure the Amazon Appstore API credentials")
        self.path = f"/api/appstore/v1/applications/{app_id}/edits"
        form = urlencode({"grant_type": "client_credentials", "scope": "appstore::apps:readwrite",
                          "client_id": client_id, "client_secret": client_secret})
        connection = http.client.HTTPSConnection("api.amazon.com", timeout=30)
        try:
            connection.request("POST", "/auth/o2/token", body=form, headers={
                "Content-Type": "application/x-www-form-urlencoded",
                "Accept": "application/json",
            })
            response = connection.getresponse()
            if response.status != 200:
                raise AmazonError("authentication", response.status, None)
            self.token = json.loads(response.read(128_000))["access_token"]
        finally:
            connection.close()

    def call(self, operation, method, suffix="", *, payload=None, apk=None, etag=None):
        status, result, tag = request(
            STORE, method, self.path + suffix, token=self.token, payload=payload, apk=apk,
            etag=etag,
        )
        if not 200 <= status < 300:
            raise AmazonError(operation, status, result)
        return result, tag


def resource_path(resource):
    identifier = resource["id"]
    if not isinstance(identifier, str) or not identifier:
        raise ValueError("Amazon did not return a valid resource ID")
    return "/" + quote(identifier, safe="")


def targeting_choices(targeting):
    return (
        targeting.get("otherAndroidDevices"),
        *(sorted((device["id"], device["status"]) for device in targeting.get(group, []))
          for group in ("amazonDevices", "nonAmazonDevices")),
    )


def device_profile(name):
    normalized = " ".join(name.casefold().replace("-", " ").split())
    if normalized in {
        "fire tv stick 4k select",
        "fire tv stick hd (2nd generation)",
        "fire tv stick 4k",
    }:
        return "vega"
    if any(marker in normalized for marker in ("automotive", "bmw", "stellantis", "wagoneer", "grand cherokee")):
        return "automotive"
    if any(marker in normalized for marker in (
        "toshiba c350", "toshiba m550", "hisense qd6qf", "hisense qd7qf",
        "xiaomi tv f 2026", "xiaomi 2k led/qled", "xiaomi 4k60hz led/qled",
        "amazon ember artline", "panasonic w70b", "insignia 4k ftv",
        "hisense a4nf", "hisense 4k (2025)", "echo show 16", "echo show 21",
        "echo show 15 (gen 2)", "tita eu 2k fos14 a950", "toshiba g700",
        "tcl qm64l",
    )):
        return "firetv"
    if any(marker in normalized for marker in ("fire tv", "firetv", "fire television")):
        return "firetv"
    if "alexa tablet" in normalized or "amazon kids tablet" in normalized:
        return "tablet"
    if any(marker in normalized for marker in (
        "kindle fire", "fire hd", "fire max", "fire tablet", "fire 7", "fire 8", "fire 10", "fire kids",
    )):
        return "tablet"
    if normalized.startswith("fire "):
        return "tablet"
    return None


def catalog_drift_details(devices, counts):
    observed = ", ".join(f"{name}={count}" for name, count in sorted(counts.items()))
    unclassified = sorted(
        f"{device['id']}: {device['name']} (status={device.get('status')})"
        for device in devices
        if isinstance(device, dict)
        and isinstance(device.get("id"), str)
        and isinstance(device.get("name"), str)
        and device_profile(device["name"]) is None
    )
    detail = "; unclassified device records: " + (
        " | ".join(unclassified) if unclassified else "none"
    )
    return f"observed counts {observed}{detail}"


def target_binary(store, edit, apk, profile, receipt, retained_legacy_device_ids=()):
    retained_legacy_device_ids = set(retained_legacy_device_ids)
    if any(not isinstance(device_id, str) or not device_id for device_id in retained_legacy_device_ids):
        raise ValueError("Amazon returned an invalid retained legacy device ID")
    path = edit + "/apks" + resource_path(apk) + "/targeting"
    targeting, etag = store.call(f"read {profile} targeting", "GET", path)
    if not isinstance(targeting, dict) or not isinstance(targeting.get("amazonDevices"), list):
        raise ValueError(f"Amazon returned invalid targeting for the {profile} APK")
    updated = json.loads(json.dumps(targeting))
    available_device_ids = {
        device.get("id") for device in updated["amazonDevices"]
        if isinstance(device, dict) and device.get("status") != "DISABLED"
    }
    missing_legacy_ids = retained_legacy_device_ids - available_device_ids
    if missing_legacy_ids:
        raise RuntimeError(
            f"Amazon no longer offers {len(missing_legacy_ids)} previously targeted legacy "
            f"device(s) for the {profile} APK; refusing to drop compatibility"
        )
    selected = 0
    class_counts = {key: 0 for key in EXPECTED_AMAZON_MODEL_COUNTS}
    for device in updated["amazonDevices"]:
        if not isinstance(device, dict) or not isinstance(device.get("id"), str) or not isinstance(device.get("name"), str):
            raise ValueError(f"Amazon returned an invalid device while targeting the {profile} APK")
        if device.get("status") not in {"TARGETING", "NOT_TARGETING", "DISABLED"}:
            raise ValueError("Amazon returned an unknown device-targeting status")
        category = device_profile(device["name"])
        if category in class_counts:
            class_counts[category] += 1
        if (category == profile or (category is None and device["id"] in retained_legacy_device_ids)) \
                and device["status"] != "DISABLED":
            device["status"] = "TARGETING"
            selected += 1
        elif device["status"] != "DISABLED":
            device["status"] = "NOT_TARGETING"
    for device in updated.get("nonAmazonDevices", []):
        if not isinstance(device, dict) or device.get("status") not in {"TARGETING", "NOT_TARGETING", "DISABLED"}:
            raise ValueError(f"Amazon returned invalid non-Amazon targeting for the {profile} APK")
        if device["status"] != "DISABLED":
            device["status"] = "NOT_TARGETING"
    if updated.get("otherAndroidDevices") != "DISABLED":
        updated["otherAndroidDevices"] = "NOT_TARGETING"
    if selected == 0:
        raise ValueError(f"Amazon reports no compatible {profile} device models for this APK")
    for category, expected in EXPECTED_AMAZON_MODEL_COUNTS.items():
        if class_counts[category] != expected:
            raise ValueError(
                f"Amazon's current {category} model catalog changed: expected {expected}, "
                f"found {class_counts[category]}; review device names before changing targeting; "
                f"{catalog_drift_details(updated['amazonDevices'], class_counts)}"
            )
    store.call(f"set {profile} targeting", "PUT", path, payload=updated, etag=require_etag(etag))
    confirmed, _ = store.call(f"verify {profile} targeting", "GET", path)
    if targeting_choices(confirmed) != targeting_choices(updated):
        raise ValueError(f"Amazon did not apply the requested {profile} device targeting")
    receipt[f"{profile}_targeted_devices"] = selected
    receipt[f"{profile}_catalog_devices"] = class_counts[profile]
    receipt["vega_catalog_devices"] = class_counts["vega"]


def attach_large_binary(store, edit, file_id):
    for delay in (2, 4, 8, 15, 30, 60, 60, 60, 60, 60, 0):
        try:
            updated, _ = store.call("attach large APK", "POST", edit + "/apks/attach",
                                    payload={"fileId": file_id})
            return updated
        except AmazonError as error:
            if not delay or error.status != 400 or error.codes != ("asset_not_ready",):
                raise
            print(f"Amazon is processing the uploaded APK. Retrying attachment in {delay} seconds.", flush=True)
            time.sleep(delay)


def replace_binary(store, edit, old, apk, code, *, existing_targeting=None):
    binary = edit + "/apks" + resource_path(old)
    if apk.stat().st_size <= LARGE_APK_BYTES:
        _, etag = store.call("read APK", "GET", binary)
        updated, _ = store.call("replace APK", "PUT", binary + "/replace", apk=apk, etag=require_etag(etag))
    else:
        targeting = existing_targeting
        if targeting is None:
            targeting, _ = store.call("read existing targeting", "GET", binary + "/targeting")
        uploaded, _ = store.call("upload large APK", "POST", edit + "/apks/large/upload", apk=apk)
        file_id = uploaded["fileId"]
        if not isinstance(file_id, str) or not file_id:
            raise ValueError("Amazon large upload did not return a file ID")
        updated = attach_large_binary(store, edit, file_id)
        if updated["versionCode"] != code or updated["id"] == old["id"]:
            raise ValueError("Amazon did not attach the expected new APK")
        _, etag = store.call("read replaced APK", "GET", binary)
        store.call("remove superseded APK from draft", "DELETE", binary, etag=require_etag(etag))
        new_path = edit + "/apks" + resource_path(updated) + "/targeting"
        current, etag = store.call("read new targeting", "GET", new_path)
        if targeting_choices(current) != targeting_choices(targeting):
            store.call("copy device targeting", "PUT", new_path, payload=targeting, etag=require_etag(etag))
        current, _ = store.call("verify device targeting", "GET", new_path)
        if targeting_choices(current) != targeting_choices(targeting):
            raise ValueError("Amazon did not preserve the existing APK device targeting")
    if updated["versionCode"] != code:
        raise ValueError("Amazon reported an unexpected replacement APK version code")
    return updated


def remove_binary_from_draft(store, edit, apk):
    binary = edit + "/apks" + resource_path(apk)
    _, etag = store.call("read superseded APK", "GET", binary)
    store.call("remove superseded APK from draft", "DELETE", binary, etag=require_etag(etag))


def existing_profile_targeting(store, edit, apk, profile):
    path = edit + "/apks" + resource_path(apk) + "/targeting"
    targeting, _ = store.call(
        f"read existing targeting for {profile} APK {apk.get('versionCode')}", "GET", path
    )
    if not isinstance(targeting, dict) or not isinstance(targeting.get("amazonDevices"), list):
        raise ValueError(f"Amazon returned invalid targeting for an existing {profile} APK")

    counts = {key: 0 for key in EXPECTED_AMAZON_MODEL_COUNTS}
    catalog = {}
    targeted = set()
    legacy_targeted = set()
    for device in targeting["amazonDevices"]:
        if not isinstance(device, dict) or not isinstance(device.get("id"), str) \
                or not isinstance(device.get("name"), str) \
                or device.get("status") not in {"TARGETING", "NOT_TARGETING", "DISABLED"}:
            raise ValueError(f"Amazon returned invalid device targeting for an existing {profile} APK")
        device_id = device["id"]
        if device_id in catalog:
            raise ValueError("Amazon returned a duplicate device ID in APK targeting")
        category = device_profile(device["name"])
        catalog[device_id] = (category, device["status"] == "DISABLED")
        if category in counts:
            counts[category] += 1
        if device["status"] == "TARGETING":
            if category not in counts:
                legacy_targeted.add(device_id)
            else:
                targeted.add(device_id)

    for category, expected in EXPECTED_AMAZON_MODEL_COUNTS.items():
        if counts[category] != expected:
            raise ValueError(
                f"Amazon's current {category} model catalog changed: expected {expected}, "
                f"found {counts[category]}; review device names before changing targeting; "
                f"{catalog_drift_details(targeting['amazonDevices'], counts)}"
            )
    for device in targeting.get("nonAmazonDevices", []):
        if not isinstance(device, dict) or device.get("status") not in {"TARGETING", "NOT_TARGETING", "DISABLED"}:
            raise ValueError(f"Amazon returned invalid non-Amazon targeting for the existing {profile} APK")
    if targeting.get("otherAndroidDevices") not in {"TARGETING", "NOT_TARGETING", "DISABLED"}:
        raise ValueError(f"Amazon returned invalid other-device targeting for the existing {profile} APK")
    return catalog, targeted, legacy_targeted, targeting


def validate_profile_variants(store, edit, variants, profile, targeting_cache=None):
    catalogs = []
    covered = set()
    retained_legacy_device_ids = set()
    for apk in variants:
        catalog, targeted, legacy_targeted, targeting = existing_profile_targeting(store, edit, apk, profile)
        if targeting_cache is not None:
            targeting_cache[apk["id"]] = targeting
        all_targeted = targeted | legacy_targeted
        if covered.intersection(all_targeted):
            raise RuntimeError(
                f"Amazon's existing {profile} APKs overlap device targeting; refusing ambiguous consolidation"
            )
        covered.update(all_targeted)
        retained_legacy_device_ids.update(legacy_targeted)
        catalogs.append(catalog)
    if any(catalog != catalogs[0] for catalog in catalogs[1:]):
        raise RuntimeError(f"Amazon returned inconsistent device catalogs across existing {profile} APKs")
    # Older releases can target a mix of device classes from one APK. Every
    # current release has a verified artifact for each class. Known devices are
    # retargeted to their matching profile, while unknown legacy device IDs stay
    # with the profile that already served them.
    return retained_legacy_device_ids


def upload_binary(store, edit, apk, code, profile, receipt):
    if apk.stat().st_size <= LARGE_APK_BYTES:
        uploaded, _ = store.call("upload new APK", "POST", edit + "/apks/upload", apk=apk)
    else:
        response, _ = store.call("upload large APK", "POST", edit + "/apks/large/upload", apk=apk)
        file_id = response.get("fileId")
        if not isinstance(file_id, str) or not file_id:
            raise ValueError("Amazon large upload did not return a file ID")
        uploaded = attach_large_binary(store, edit, file_id)
    if not isinstance(uploaded, dict) or not uploaded.get("id") or uploaded.get("versionCode") != code:
        raise ValueError(f"Amazon did not add the expected {profile} APK")
    target_binary(store, edit, uploaded, profile, receipt)


def profile_for_version_code(code):
    if type(code) is not int or code < 1:
        raise ValueError("Amazon returned an invalid APK version code")
    if code < 500_000_000:
        return "firetv"
    if code < 1_000_000_000:
        return "tablet"
    if code < 2_000_000_000:
        return "automotive"
    raise ValueError("Amazon returned an APK outside the supported device-profile ranges")


def existing_binary_profile(apk):
    if not isinstance(apk, dict):
        raise RuntimeError("Amazon returned an invalid APK record")
    name = apk.get("name")
    if isinstance(name, str) and re.search(r"vega|vpkg", name, re.IGNORECASE):
        return None
    code = apk.get("versionCode")
    if type(code) is int and code < 1_000:
        raise RuntimeError(
            "Amazon returned an existing binary with a low version code and no Vega/VPKG name; "
            "refusing to classify it as a Fire OS APK"
        )
    return profile_for_version_code(code)


def fill_required_release_notes(store, edit, tag):
    listings_path = edit + "/listings"
    result, _ = store.call("list store locales", "GET", listings_path)
    for language, listing in result["listings"].items():
        if (listing.get("recentChanges") or "").strip():
            continue
        path = listings_path + "/" + quote(language, safe="")
        current, etag = store.call("read localized listing", "GET", path)
        if (current.get("recentChanges") or "").strip():
            continue
        current["recentChanges"] = (
            f"Pleazyng {tag[1:]} for Fire TV, Fire tablets, and Amazon Automotive. "
            "Full release notes are available in the Pleazyng project on GitHub."
        )
        store.call("set required release notes", "PUT", path, payload=current, etag=require_etag(etag))


def submit(store, packages, tag, receipt):
    active, _ = store.call("read open edit", "GET")
    if active and active.get("id"):
        raise RuntimeError("Amazon has an open edit. Automatic delivery will wait for it to be resolved.")
    created, _ = store.call("create edit", "POST")
    edit = resource_path(created)
    receipt["edit_id"] = created["id"]
    commit_attempted = False
    try:
        existing, _ = store.call("list copied APKs", "GET", edit + "/apks")
        if not isinstance(existing, list) or not existing:
            raise RuntimeError("Amazon returned no existing APKs for the application")
        variants_by_profile = {}
        vega_build_numbers = []
        for old in existing:
            profile = existing_binary_profile(old)
            if profile is None:
                if type(old.get("versionCode")) is int:
                    vega_build_numbers.append(old["versionCode"])
                continue
            variants_by_profile.setdefault(profile, []).append(old)
        if vega_build_numbers:
            receipt["ignored_vega_build_numbers"] = sorted(vega_build_numbers)
        if not variants_by_profile:
            raise RuntimeError("Amazon returned no existing Fire OS APKs for the application")
        old_by_profile = {}
        for profile, variants in variants_by_profile.items():
            codes = [item.get("versionCode") for item in variants]
            if len(set(codes)) != len(codes):
                raise RuntimeError(f"Amazon has duplicate version codes among existing {profile} APKs")
            old_by_profile[profile] = max(variants, key=lambda item: item["versionCode"])
        receipt["previous_version_codes"] = {
            profile: item["versionCode"] for profile, item in old_by_profile.items()
        }
        receipt["existing_version_codes"] = {
            profile: sorted(item["versionCode"] for item in variants)
            for profile, variants in variants_by_profile.items()
        }
        requested = {profile: item["version_code"] for profile, item in packages.items()}
        if set(packages) != {"firetv", "tablet", "automotive"}:
            raise ValueError("Amazon submission requires all three device-profile APKs")
        if all(old_by_profile.get(profile, {}).get("versionCode", 0) >= code
               for profile, code in requested.items()):
            return "already_current_or_newer"
        for profile, item in packages.items():
            old = old_by_profile.get(profile)
            if old:
                current_code = old["versionCode"]
                if current_code >= item["version_code"]:
                    raise RuntimeError(f"Amazon {profile} APK is already at or ahead of the requested version")
                variants = variants_by_profile[profile]
                targeting_cache = {}
                retained_legacy_device_ids = validate_profile_variants(
                    store, edit, variants, profile, targeting_cache=targeting_cache
                )
                if len(variants) > 1:
                    receipt.setdefault("superseded_version_codes", {})[profile] = sorted(
                        apk["versionCode"] for apk in variants if apk["id"] != old["id"]
                    )
                updated_apk = replace_binary(
                    store, edit, old, item["apk"], item["version_code"],
                    existing_targeting=targeting_cache[old["id"]],
                )
                for superseded in variants_by_profile[profile]:
                    if superseded["id"] != old["id"]:
                        remove_binary_from_draft(store, edit, superseded)
                target_binary(
                    store, edit, updated_apk, profile, receipt,
                    retained_legacy_device_ids=retained_legacy_device_ids,
                )
            else:
                upload_binary(store, edit, item["apk"], item["version_code"], profile, receipt)
        versions, _ = store.call("verify draft APKs", "GET", edit + "/apks")
        if not isinstance(versions, list):
            raise RuntimeError("Amazon returned an invalid draft APK inventory")
        actual = {}
        final_vega_build_numbers = []
        for item in versions:
            profile = existing_binary_profile(item)
            if profile is None:
                code = item.get("versionCode")
                if type(code) is int:
                    final_vega_build_numbers.append(code)
                continue
            if profile in actual:
                raise RuntimeError(f"The Amazon draft contains duplicate {profile} APKs")
            actual[profile] = item["versionCode"]
        if final_vega_build_numbers:
            receipt["ignored_vega_build_numbers"] = sorted(
                set(receipt.get("ignored_vega_build_numbers", [])) | set(final_vega_build_numbers)
            )
        if actual != requested:
            raise RuntimeError("The Amazon draft does not contain the three expected device-profile APKs")
        fill_required_release_notes(store, edit, tag)
        _, etag = store.call("read draft before validation", "GET", edit)
        _, etag = store.call("validate draft", "POST", edit + "/validate", etag=require_etag(etag))
        if not etag:
            _, etag = store.call("read validated draft", "GET", edit)
        commit_etag = require_etag(etag)
        commit_attempted = True
        receipt["commit_attempted"] = True
        store.call("submit for review", "POST", edit + "/commit", etag=commit_etag)
        return "submitted_for_review"
    finally:
        if not commit_attempted:
            try:
                _, etag = store.call("read task draft before cleanup", "GET", edit)
                store.call("remove task draft", "DELETE", edit, etag=require_etag(etag))
            except (AmazonError, RuntimeError, OSError, http.client.HTTPException):
                receipt["draft_cleanup_required"] = True
                raise


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--probe", action="store_true")
    parser.add_argument("--apk", type=Path)
    parser.add_argument("--version-code", type=int)
    parser.add_argument("--tablet-apk", type=Path)
    parser.add_argument("--tablet-version-code", type=int)
    parser.add_argument("--automotive-apk", type=Path)
    parser.add_argument("--automotive-version-code", type=int)
    parser.add_argument("--tag")
    parser.add_argument("--sha256")
    parser.add_argument("--receipt", type=Path, required=True)
    args = parser.parse_args()
    if not args.probe and (not args.apk or not args.apk.is_file() or not args.version_code
                           or not args.tablet_apk or not args.tablet_apk.is_file() or not args.tablet_version_code
                           or not args.automotive_apk or not args.automotive_apk.is_file() or not args.automotive_version_code
                           or not re.fullmatch(r"v[0-9]+\.[0-9]+\.[0-9]+", args.tag or "")
                           or not args.sha256
                           or not re.fullmatch(r"[0-9a-f]{64}", args.sha256)):
        parser.error("submission requires a verified APK, release tag, version code, and SHA256")
    receipt = {"state": "failed", "release_tag": args.tag,
               "version_codes": {"firetv": args.version_code, "tablet": args.tablet_version_code,
                                 "automotive": args.automotive_version_code},
               "apk_sha256": {"firetv": args.sha256}}
    try:
        store = Appstore(os.environ.get("AMAZON_APPSTORE_APP_ID", ""),
                         os.environ.get("AMAZON_APPSTORE_CLIENT_ID", ""),
                         os.environ.get("AMAZON_APPSTORE_CLIENT_SECRET", ""))
        if args.probe:
            active, _ = store.call("read open edit", "GET")
            receipt["state"] = "authenticated"
            receipt["open_edit"] = bool(active and active.get("id"))
        else:
            packages = {
                "firetv": {"apk": args.apk, "version_code": args.version_code},
                "tablet": {"apk": args.tablet_apk, "version_code": args.tablet_version_code},
                "automotive": {"apk": args.automotive_apk, "version_code": args.automotive_version_code},
            }
            for profile, package in packages.items():
                if profile_for_version_code(package["version_code"]) != profile:
                    raise ValueError(f"Amazon {profile} APK has a version code in another profile's range")
                with package["apk"].open("rb") as stream:
                    digest = hashlib.file_digest(stream, "sha256").hexdigest()
                if profile == "firetv" and digest != args.sha256:
                    raise ValueError("Amazon Fire TV APK digest does not match its verified release receipt")
                receipt["apk_sha256"][profile] = digest
            receipt["state"] = submit(store, packages, args.tag, receipt)
        print(f"Amazon delivery state: {receipt['state']}")
    except (RuntimeError, ValueError, KeyError, TypeError, OSError, http.client.HTTPException) as error:
        receipt["error"] = str(error)
        print(receipt["error"], file=sys.stderr)
        return 1
    finally:
        args.receipt.write_text(json.dumps(receipt, indent=2) + "\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
