#!/usr/bin/env python3
"""Choose compatible hosted/JIT pools from a fresh broker capacity receipt.

A repository variable carries public scheduling metadata, never credentials.
Absent, malformed or old receipts do not establish private capacity. The
controller itself remains hosted so an offline broker cannot strand the plan.
"""
from __future__ import annotations

import argparse
from datetime import datetime, timezone
import json
import math
import os
from pathlib import Path

REPOSITORY = 'snapetech-org/pleazyng'
MAX_AGE_SECONDS = 180
PLATFORMS = ('linux_x64', 'linux_arm64', 'windows_x64', 'windows_arm64', 'macos_arm64')
PRIVATE_JIT_PLATFORMS = {'linux_x64', 'macos_arm64'}
POOLS = ('hybrid', 'public', 'private')
APPLE_POOLS = ('auto', 'hosted', 'private')
WORKFLOWS = ('.github/workflows/build.yml', '.github/workflows/ci.yml', '.github/workflows/tizen.yml')


def _number(value):
    if type(value) not in (float, int) or value < 0:
        return False
    try:
        return math.isfinite(value)
    except OverflowError:
        return False


def capacity_receipt(raw: str, *, now: datetime, repository: str):
    """Validate the entire envelope before trusting any capacity or budget."""
    if not raw:
        return None, 'capacity_not_reported'
    if len(raw.encode()) > 32768:
        return None, 'capacity_receipt_too_large'
    try:
        value = json.loads(raw)
        if not isinstance(value, dict) or value.get('schema_version') != 1 or value.get('repository') != repository:
            raise ValueError('envelope')
        observed = datetime.fromisoformat(value['observed_at'].replace('Z', '+00:00'))
        if observed.tzinfo is None:
            raise ValueError('timezone')
        age = (now - observed).total_seconds()
        if age < -30 or age > MAX_AGE_SECONDS:
            return None, 'capacity_receipt_stale'
        workflows = value.get('admitted_workflows')
        if not isinstance(workflows, list) or any(path not in WORKFLOWS for path in workflows):
            raise ValueError('admission')
        platforms = value.get('platforms')
        if not isinstance(platforms, dict) or any(key not in PLATFORMS for key in platforms):
            raise ValueError('platforms')
        for report in platforms.values():
            if (not isinstance(report, dict) or type(report.get('ready')) is not bool
                    or type(report.get('slots')) is not int or report['slots'] < 0
                    or not _number(report.get('free_disk_gib'))):
                raise ValueError('capacity')
        hosted = value.get('hosted', {})
        if not isinstance(hosted, dict):
            raise ValueError('hosted')
        for key in ('free_available', 'paid_available'):
            if key in hosted and type(hosted[key]) is not bool:
                raise ValueError('billing')
        if 'remaining_budget_usd' in hosted and not _number(hosted['remaining_budget_usd']):
            raise ValueError('billing')
        return value, 'fresh_capacity_receipt'
    except (ValueError, TypeError, KeyError, AttributeError):
        return None, 'capacity_receipt_invalid'


def trusted_context(repository, event, ref, actor):
    return (repository == REPOSITORY and actor == 'snapetech' and event == 'workflow_dispatch'
            and ref == 'refs/heads/main')


def plan(pool, raw, *, repository=REPOSITORY, event='workflow_dispatch', ref='refs/heads/main',
         workflow='.github/workflows/ci.yml', actor='snapetech', apple_pool='auto', now=None):
    if pool not in POOLS:
        raise ValueError('runner_pool must be hybrid, public or private')
    if apple_pool not in APPLE_POOLS:
        raise ValueError('apple_runner_pool must be auto, hosted or private')
    if workflow not in WORKFLOWS:
        raise ValueError('Unknown runner-selection workflow')
    now = now or datetime.now(timezone.utc)
    receipt, observation = capacity_receipt(raw, now=now, repository=repository)
    trusted = trusted_context(repository, event, ref, actor)
    admitted = trusted and receipt is not None and workflow in receipt['admitted_workflows']
    hosted = receipt.get('hosted', {}) if receipt else {}
    hosted_budget_known = bool(receipt and any(
        key in hosted for key in ('free_available', 'paid_available', 'remaining_budget_usd')
    ))
    # Standard hosted runners remain the fallback when the account-wide
    # allowance is not reported. A fresh, compatible private slot can serve
    # trusted main work while hosted allowance is unknown or exhausted.
    hosted_available = (hosted.get('free_available', True)
                        or (hosted.get('paid_available', False)
                            and hosted.get('remaining_budget_usd', 0) > 0))
    routes, reasons = {}, {}
    for platform in PLATFORMS:
        capacity = receipt['platforms'].get(platform, {}) if admitted else {}
        private_available = (platform in PRIVATE_JIT_PLATFORMS
                             and capacity.get('ready') is True and capacity.get('slots', 0) > 0)
        if platform == 'macos_arm64' and apple_pool == 'hosted':
            requested = 'public'
        elif platform == 'macos_arm64' and apple_pool == 'private':
            requested = 'private'
        elif pool == 'private':
            requested = 'private'
        elif pool == 'hybrid' and private_available and (not hosted_budget_known or not hosted_available):
            requested = 'private'
        else:
            requested = 'public'
        if not trusted:
            routes[platform], reasons[platform] = 'public', 'source_not_admitted_to_jit_uses_hosted'
        elif requested != 'public' and private_available:
            routes[platform], reasons[platform] = 'private', 'compatible_jit_capacity_available'
        elif requested == 'private':
            routes[platform], reasons[platform] = 'unavailable', 'requested_jit_capacity_unavailable'
        elif hosted_available:
            routes[platform], reasons[platform] = 'public', 'compatible_hosted_fallback'
        else:
            routes[platform], reasons[platform] = 'unavailable', 'no_compatible_capacity_within_budget'
    if workflow == '.github/workflows/ci.yml':
        # The reader JIT identity has no sudo and its image lacks Chromium's
        # shared libraries. Do not borrow another job's privileged route.
        if not trusted or (pool != 'private' and hosted_available):
            routes['reader_browser'] = 'public'
            reasons['reader_browser'] = 'hosted_chromium_system_dependencies'
        else:
            routes['reader_browser'] = 'unavailable'
            reasons['reader_browser'] = 'no_compatible_browser_capacity'
    webos = receipt['platforms'].get('linux_x64', {}) if admitted else {}
    if (trusted and webos.get('ready') is True and webos.get('slots', 0) > 0
            and webos.get('free_disk_gib', 0) >= 60):
        # Standard hosted runners do not satisfy this workload. "public" keeps
        # its documented storage-overflow exception until an actual supported
        # larger-hosted class is configured and measured.
        routes['webos'], reasons['webos'] = 'private', 'verified_60_gib_jit_capacity'
    else:
        routes['webos'], reasons['webos'] = 'unavailable', 'webos_requires_60_gib_available_capacity'
    return {
        'schema_version': 1, 'repository': repository, 'source_ref': ref,
        'requested_pool': pool, 'requested_apple_pool': apple_pool, 'observation': observation,
        'observed_at': receipt.get('observed_at') if receipt else None,
        'trusted': trusted, 'routes': routes, 'reasons': reasons,
        'hosted_budget_known': hosted_budget_known,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--workflow', required=True, choices=WORKFLOWS)
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    result = plan(
        os.environ.get('REQUESTED_RUNNER_POOL') or 'hybrid',
        os.environ.get('RUNNER_CAPACITY_RECEIPT', ''),
        repository=os.environ.get('GITHUB_REPOSITORY', ''),
        event=os.environ.get('GITHUB_EVENT_NAME', ''), ref=os.environ.get('GITHUB_REF', ''),
        workflow=args.workflow, actor=os.environ.get('GITHUB_ACTOR', ''),
        apple_pool=os.environ.get('REQUESTED_APPLE_RUNNER_POOL') or 'auto',
    )
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(result, indent=2) + '\n', encoding='utf-8')
    if os.environ.get('GITHUB_OUTPUT'):
        with open(os.environ['GITHUB_OUTPUT'], 'a', encoding='utf-8') as output:
            if args.workflow == '.github/workflows/build.yml':
                # Independent of the signing route. Only captured releases consume this output.
                intel = plan(result['requested_pool'], os.environ.get('RUNNER_CAPACITY_RECEIPT', ''),
                             repository=result['repository'], event=os.environ.get('GITHUB_EVENT_NAME', ''),
                             ref=result['source_ref'], actor=os.environ.get('GITHUB_ACTOR', ''),
                             workflow=args.workflow, apple_pool='private')
                route = 'private' if intel['routes']['macos_arm64'] == 'private' else 'public'
                output.write(f'intel_rosetta={route}\n')
            for key, route in result['routes'].items():
                output.write(f'{key}={route}\n')
    if os.environ.get('GITHUB_STEP_SUMMARY'):
        with open(os.environ['GITHUB_STEP_SUMMARY'], 'a', encoding='utf-8') as summary:
            summary.write('### Runner selection\n\n')
            summary.write(f"Capacity evidence: `{result['observation']}`.\n\n")
            summary.write('| Workload | Selected pool | Reason |\n|---|---|---|\n')
            for key, route in result['routes'].items():
                summary.write(f"| {key} | {route} | {result['reasons'][key]} |\n")


if __name__ == '__main__':
    main()
