"""Deploy only the isolated Pleazyng billing test Worker."""
import argparse
from contextlib import ExitStack
import json
import os
from pathlib import Path
import re
import sys

import requests

WORKER = 'pleazyng-billing-test'
HOST = 'pleazyng-billing-test.snape.tech'
DO_NAMESPACE = '794cf88feae34dce997c5f9931381044'
RATE_LIMIT_NAMESPACE = '182799'
SECRET_BINDINGS = {
    'BILLING_ROLLOUT', 'GIFT_FROM', 'PLEAZYNG_APPLE', 'PLEAZYNG_PLAY',
    'RESEND_KEY', 'TEST_HASH', 'TEST_INBOX',
}
ROOT = Path(__file__).resolve().parent


def metadata():
    return {
        'keep_bindings': ['secret_text'],
        'main_module': 'sandbox.mjs',
        'compatibility_date': '2026-11-06',
        'compatibility_flags': ['nodejs_compat'],
        'usage_model': 'standard',
        'bindings': [
            {'type': 'durable_object_namespace', 'name': 'ACCOUNTS',
             'class_name': 'SandboxAccounts', 'namespace_id': DO_NAMESPACE},
            {'type': 'ratelimit', 'name': 'ACCOUNT_LIMIT',
             'namespace_id': RATE_LIMIT_NAMESPACE,
             'simple': {'limit': 30, 'period': 60}},
        ],
        'observability': {
            'enabled': False,
            'logs': {'enabled': False, 'invocation_logs': False, 'persist': False},
            'traces': {'enabled': False, 'persist': False},
        },
    }


def api_request(method, url, headers, *, params=None, files=None):
    try:
        response = requests.request(method, url, headers=headers, params=params,
                                    files=files, timeout=45, allow_redirects=False)
        payload = response.json()
    except (requests.RequestException, ValueError):
        sys.exit('Cloudflare request failed; response details were suppressed')
    if not response.ok or not payload.get('success'):
        sys.exit(f'Cloudflare request failed with HTTP {response.status_code}; response details were suppressed')
    return payload.get('result')


def preflight(account, headers):
    base = f'https://api.cloudflare.com/client/v4/accounts/{account}'
    settings = api_request('GET', f'{base}/workers/scripts/{WORKER}/settings', headers)
    bindings = {item.get('name'): item for item in settings.get('bindings', [])}
    if any(bindings.get(name, {}).get('type') != 'secret_text' for name in SECRET_BINDINGS):
        sys.exit('Sandbox preflight failed: expected secret bindings are missing')
    accounts = bindings.get('ACCOUNTS', {})
    if (accounts.get('type') != 'durable_object_namespace' or
            accounts.get('class_name') != 'SandboxAccounts' or
            accounts.get('namespace_id') != DO_NAMESPACE):
        sys.exit('Sandbox preflight failed: Durable Object binding does not match')
    limit = bindings.get('ACCOUNT_LIMIT', {})
    if (limit.get('type') != 'ratelimit' or
            limit.get('namespace_id') != RATE_LIMIT_NAMESPACE or
            limit.get('simple') != {'limit': 30, 'period': 60}):
        sys.exit('Sandbox preflight failed: rate-limit binding does not match')
    domains = api_request('GET', f'{base}/workers/domains', headers,
                          params={'service': WORKER, 'hostname': HOST})
    if not any(domain.get('service') == WORKER and domain.get('hostname') == HOST and
               domain.get('enabled') is True and domain.get('previews_enabled') is False
               for domain in domains):
        sys.exit('Sandbox preflight failed: expected test hostname is not attached safely')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--dry-run', action='store_true', help='validate and print the sandbox-only upload plan')
    args = parser.parse_args()

    files_to_upload = ['sandbox.mjs', 'accounts.mjs', 'stores.mjs', 'claim.mjs']
    if any(not (ROOT / name).is_file() for name in files_to_upload):
        sys.exit('Sandbox upload source is incomplete')
    upload_metadata = metadata()
    if upload_metadata['main_module'] != 'sandbox.mjs' or WORKER != 'pleazyng-billing-test':
        sys.exit('Refusing an unexpected Worker target')
    if args.dry_run:
        print(json.dumps({'worker': WORKER, 'hostname': HOST,
                          'main_module': upload_metadata['main_module'],
                          'files': files_to_upload,
                          'retained_binding_types': upload_metadata['keep_bindings'],
                          'resource_bindings': [binding['name'] for binding in upload_metadata['bindings']],
                          'observability_enabled': upload_metadata['observability']['enabled']}, indent=2))
        return

    account = os.environ.get('CLOUDFLARE_ACCOUNT_ID', '')
    token = os.environ.get('CLOUDFLARE_ACCOUNT_API_TOKEN', '')
    if not re.fullmatch(r'[0-9a-f]{32}', account) or not token:
        sys.exit('Missing Cloudflare deployment configuration')
    headers = {'Authorization': 'Bearer ' + token}
    preflight(account, headers)
    url = f'https://api.cloudflare.com/client/v4/accounts/{account}/workers/scripts/{WORKER}'
    with ExitStack() as stack:
        files = {
            'metadata': (None, json.dumps(upload_metadata), 'application/json'),
        }
        for name in files_to_upload:
            stream = stack.enter_context((ROOT / name).open('rb'))
            files[name] = (name, stream, 'application/javascript+module')
        api_request('PUT', url, headers, files=files)
    print(f'Uploaded {WORKER}; existing secret bindings and hostname were retained')


if __name__ == '__main__':
    main()
