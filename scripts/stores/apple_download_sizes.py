#!/usr/bin/env python3
"""Record Apple's reported iOS download sizes for an exact processed build.

This performs GET requests only and never uploads or changes review state. The
normal delivery records unknown/pending metrics without failing a valid upload.
Use --strict to require every reported variant to fit the 195 MB target.

Apple can change these estimates when it encrypts and recompresses the app for
distribution, so this receipt does not claim a final distribution size.
"""

import argparse
from datetime import datetime, timezone
import json
from pathlib import Path
import re
import sys
import tempfile
import time
from urllib.parse import quote, urlsplit

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from build_apple_store_archive import AppleProfileAPI, BUNDLE, _apple_api_token


APP_ID = '6826955231'
TARGET_BYTES = 195_000_000
CELLULAR_LIMIT_BYTES = 200_000_000
MAX_REQUESTS = 16
REQUEST_WINDOW_SECONDS = 90
SOURCE = 'app_store_connect_build_bundle_file_sizes'


class ReadOnlySizesAPI:
    """Bound both pagination and time, including unexpected next-page links.

    No request starts after the 90-second window; the shared client applies a
    60-second socket timeout to each request. There is no polling or retry.
    """

    def __init__(self, api, *, clock=time.monotonic):
        self.api = api
        self.clock = clock
        self.deadline = clock() + REQUEST_WINDOW_SECONDS
        self.requests = 0

    def get(self, path):
        if self.requests >= MAX_REQUESTS or self.clock() >= self.deadline:
            raise ValueError('Apple size request budget exceeded')
        self.requests += 1
        return self.api.request(path, method='GET')

    def items(self, path):
        endpoint = urlsplit(path).path
        items, seen = [], set()
        while path:
            parsed = urlsplit(path)
            if (parsed.path != endpoint or parsed.fragment
                    or (parsed.scheme, parsed.netloc) not in {
                        ('', ''), ('https', 'api.appstoreconnect.apple.com')}):
                raise ValueError('Unexpected Apple size pagination destination')
            path = parsed.path + ('?' + parsed.query if parsed.query else '')
            if path in seen:
                raise ValueError('Repeated Apple size pagination page')
            seen.add(path)
            page = self.get(path)
            if not isinstance(page.get('data'), list):
                raise ValueError('Malformed Apple size resource list')
            items.extend(page['data'])
            links = page.get('links', {})
            if not isinstance(links, dict):
                raise ValueError('Malformed Apple size pagination links')
            path = links.get('next')
            if path is not None and (not isinstance(path, str) or not path):
                raise ValueError('Malformed Apple size pagination link')
        return items


def unknown(reason):
    return {
        'schema_version': 1,
        'source': SOURCE,
        'checked_at': datetime.now(timezone.utc).isoformat(),
        'state': 'unknown',
        'reason': reason,
        'target_bytes': TARGET_BYTES,
        'cellular_limit_bytes': CELLULAR_LIMIT_BYTES,
        'metrics_complete': False,
        'within_target': None,
        'within_cellular_limit': None,
        'max_download_bytes': None,
        'max_install_bytes': None,
        'final_distribution_size_confirmed': False,
        'variants': [],
    }


def _identity(receipt):
    if (receipt.get('app_id') != APP_ID or receipt.get('bundle_id') != BUNDLE
            or receipt.get('platform') != 'IOS' or receipt.get('processing_state') != 'VALID'
            or not isinstance(receipt.get('asc_build_id'), str)
            or not re.fullmatch(r'[A-Za-z0-9-]{1,100}', receipt['asc_build_id'])
            or not re.fullmatch(r'[0-9]+\.[0-9]+\.[0-9]+', str(receipt.get('marketing_version', '')))
            or not re.fullmatch(r'[1-9][0-9]*', str(receipt.get('build_number', '')))):
        raise ValueError('Expected an exact VALID Pleazyng iOS processing receipt')
    return receipt['asc_build_id']


def _resource(response, kind):
    data = response.get('data')
    if (not isinstance(data, dict) or data.get('type') != kind
            or not isinstance(data.get('attributes'), dict)):
        raise ValueError('Malformed Apple size identity resource')
    return data


def _bytes(value):
    if value is None:
        return None
    if type(value) is not int or value <= 0:
        raise ValueError('Malformed Apple download or install byte count')
    return value


def collect(api, receipt):
    """Read every main-app variant, verifying app/version/build before sizes."""
    build_id = _identity(receipt)
    api = ReadOnlySizesAPI(api)
    path = f'/v1/builds/{build_id}'
    # buildBundles is an included relationship on Read Build. Its apparent
    # /builds/{id}/buildBundles URL is not a supported public list operation.
    response = api.get(path + '?include=buildBundles&limit%5BbuildBundles%5D=50')
    build = _resource(response, 'builds')
    app = _resource(api.get(path + '/app'), 'apps')
    version = _resource(api.get(path + '/preReleaseVersion'), 'preReleaseVersions')
    if (build.get('id') != build_id
            or build['attributes'].get('version') != str(receipt['build_number'])
            or build['attributes'].get('processingState') != 'VALID'
            or app.get('id') != APP_ID or app['attributes'].get('bundleId') != BUNDLE
            or version['attributes'].get('platform') != 'IOS'
            or version['attributes'].get('version') != receipt['marketing_version']):
        raise ValueError('Apple size build identity does not match the processing receipt')

    result = unknown('main_app_bundle_pending')
    result['asc_build_id'] = build_id
    result['marketing_version'] = receipt['marketing_version']
    result['build_number'] = str(receipt['build_number'])
    relationships = build.get('relationships', {})
    if not isinstance(relationships, dict):
        raise ValueError('Malformed Apple build relationships')
    relationship = relationships.get('buildBundles', {})
    if not isinstance(relationship, dict):
        raise ValueError('Malformed Apple build bundle relationship')
    links = relationship.get('data', [])
    if not isinstance(links, list):
        raise ValueError('Malformed Apple build bundle linkage')
    linked_ids = set()
    for link in links:
        if (not isinstance(link, dict) or link.get('type') != 'buildBundles'
                or not isinstance(link.get('id'), str) or not link['id']
                or link['id'] in linked_ids):
            raise ValueError('Malformed Apple build bundle linkage')
        linked_ids.add(link['id'])
    metadata, pagination = relationship.get('meta', {}), relationship.get('links', {})
    if not isinstance(metadata, dict) or not isinstance(pagination, dict):
        raise ValueError('Malformed Apple build bundle pagination')
    paging = metadata.get('paging', {})
    if not isinstance(paging, dict):
        raise ValueError('Malformed Apple build bundle pagination')
    total = paging.get('total')
    if ((total is not None and total != len(linked_ids))
            or pagination.get('next') or len(linked_ids) >= 50):
        result['reason'] = 'build_bundle_listing_incomplete'
        return result
    bundles = response.get('included', [])
    if not isinstance(bundles, list):
        raise ValueError('Malformed Apple included build bundles')
    main = []
    included_ids = set()
    for bundle in bundles:
        if (not isinstance(bundle, dict) or bundle.get('type') != 'buildBundles'
                or not isinstance(bundle.get('attributes'), dict)
                or not isinstance(bundle.get('id'), str)
                or bundle.get('id') not in linked_ids or bundle['id'] in included_ids):
            raise ValueError('Malformed Apple build bundle')
        included_ids.add(bundle['id'])
        attrs = bundle['attributes']
        if attrs.get('bundleId') == BUNDLE and attrs.get('bundleType') == 'APP':
            main.append(bundle)
    if included_ids != linked_ids:
        result['reason'] = 'build_bundle_listing_incomplete'
        return result
    if not main:
        return result
    if len(main) != 1:
        raise ValueError('Expected exactly one main Apple app bundle')
    bundle_id = main[0].get('id')
    if not isinstance(bundle_id, str) or not 1 <= len(bundle_id) <= 512:
        raise ValueError('Malformed Apple build bundle ID')
    result['asc_build_bundle_id'] = bundle_id
    result['bundle_id'] = BUNDLE
    # The main APP bundle supplies its download variants. App Clips and Watch
    # apps are separate downloads; adding their sizes would invent a total.
    sizes = api.items(f'/v1/buildBundles/{quote(bundle_id, safe="")}/buildBundleFileSizes?limit=200')
    result['reason'] = 'download_metrics_pending'
    seen = set()
    for size in sizes:
        if (not isinstance(size, dict) or size.get('type') != 'buildBundleFileSizes'
                or not isinstance(size.get('attributes'), dict)):
            raise ValueError('Malformed Apple build bundle file size')
        attrs = size['attributes']
        device, os_version = attrs.get('deviceModel'), attrs.get('osVersion')
        if (not isinstance(device, str) or not device
                or (os_version is not None and not isinstance(os_version, str))):
            raise ValueError('Malformed Apple device size variant')
        key = device, os_version
        if key in seen:
            raise ValueError('Duplicate Apple device size variant')
        seen.add(key)
        result['variants'].append({
            'device_model': device,
            'os_version': os_version,
            'download_bytes': _bytes(attrs.get('downloadBytes')),
            'install_bytes': _bytes(attrs.get('installBytes')),
        })
    result['variants'].sort(key=lambda item: (item['device_model'], item['os_version'] or ''))
    downloads = [row['download_bytes'] for row in result['variants'] if row['download_bytes'] is not None]
    installs = [row['install_bytes'] for row in result['variants'] if row['install_bytes'] is not None]
    maximum = result['max_download_bytes'] = max(downloads, default=None)
    result['max_install_bytes'] = max(installs, default=None)
    complete = result['metrics_complete'] = bool(sizes) and len(downloads) == len(sizes)
    for field, limit in [('within_target', TARGET_BYTES), ('within_cellular_limit', CELLULAR_LIMIT_BYTES)]:
        result[field] = False if maximum is not None and maximum > limit else (True if complete else None)
    if result['within_cellular_limit'] is False:
        result['state'] = 'over_cellular_limit'
    elif result['within_target'] is False:
        result['state'] = 'over_target'
    elif complete:
        result['state'] = 'within_target'
    if complete:
        result['reason'] = 'reported_sizes_available'
    return result


def summary(result):
    maximum = result['max_download_bytes']
    size = f'{maximum / 1_000_000:.2f} MB' if maximum is not None else 'unknown'
    return (f"App Store Connect download size: {result['state']}; reported maximum {size}; "
            'target 195 MB; cellular limit 200 MB. Final distribution size remains unconfirmed.')


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--processing-receipt', type=Path, required=True,
                        help='Append qualification to an existing exact iOS processing receipt')
    parser.add_argument('--strict', action='store_true',
                        help='Exit 2 unless all reported download sizes are within 195 MB')
    args = parser.parse_args(argv)
    receipt = json.loads(args.processing_receipt.read_text())
    if not isinstance(receipt, dict):
        raise ValueError('Processing receipt must be an object')
    result = unknown('size_check_unavailable')
    try:
        _identity(receipt)
        with tempfile.TemporaryDirectory(prefix='pleazyng-apple-size-') as directory:
            api = AppleProfileAPI(_apple_api_token(Path(directory)))
            result = collect(api, receipt)
    except (OSError, RuntimeError, ValueError):
        # Do not log API response bodies or credentials, and do not turn a
        # successful upload into a failed delivery when metrics are unavailable.
        pass
    receipt['download_size_qualification'] = result
    temporary = args.processing_receipt.with_name(args.processing_receipt.name + '.tmp')
    temporary.write_text(json.dumps(receipt, indent=2) + '\n')
    temporary.replace(args.processing_receipt)
    print(summary(result))
    return 2 if args.strict and result['within_target'] is not True else 0


if __name__ == '__main__':
    raise SystemExit(main())
