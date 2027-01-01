#!/usr/bin/env python3
"""Behavior tests for the privileged build-workflow guard."""

from pathlib import Path
from contextlib import redirect_stderr
import io
import runpy
import json
import os
import re
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch
import yaml


ROOT = Path(__file__).resolve().parents[2]
CHECKER = ROOT / "scripts/checks/check_build_workflow.py"
WORKFLOW = ROOT / ".github/workflows/build.yml"
SETUP_FLUTTER_GIT = ROOT / ".github/actions/setup-flutter-git/action.yml"
WINDOWS_CMAKE = ROOT / "windows/CMakeLists.txt"
WINDOWS_MPV_DOWNLOADER = ROOT / "windows/tool/download-pinned-mpv.ps1"
MPV_BUILD_LOCK = ROOT / "mpv-build.lock.json"
WINDOWS_SIMDUTF_DOWNLOADER = ROOT / "windows/tool/download-pinned-simdutf.ps1"
WINDOWS_WINSPARKLE_DOWNLOADER = ROOT / "windows/tool/download-pinned-winsparkle.ps1"
WINDOWS_SDL3_DOWNLOADER = ROOT / "windows/tool/download-pinned-sdl3.ps1"
WINDOWS_TORRENT_DEPENDENCIES_DOWNLOADER = (
    ROOT / "windows/tool/download-pinned-torrent-dependencies.ps1"
)
WINDOWS_TOOLCHAIN_LOCK = ROOT / "windows/tool/build-toolchain.lock.json"
PLEZY_TORRENT_CMAKE = ROOT / "packages/plezy_torrent/src/CMakeLists.txt"
STEAM_CMAKE = ROOT / "native/games/steam/CMakeLists.txt"
APPLE_NATIVE_ACTION = ROOT / ".github/actions/apple-native-reliability/action.yml"


class BuildWorkflowGuardTest(unittest.TestCase):
    def test_release_ci_reuses_validated_private_apple_route_when_pool_is_automatic(self):
        workflow = yaml.safe_load((ROOT / '.github/workflows/ci.yml').read_text())
        macos_route = workflow['jobs']['select-runners']['outputs']['macos_arm64']

        self.assertIn("inputs.apple_runner_pool != 'hosted'", macos_route)
        self.assertIn("inputs.release_apple_route == 'private'", macos_route)
        self.assertIn("github.event_name == 'workflow_dispatch'", macos_route)

    def test_failed_preassembly_recovery_retry_keeps_its_guarded_identity(self):
        workflow = self._workflow()
        run_name = next(line for line in workflow.splitlines() if line.startswith('run-name:'))
        self.assertIn("startsWith(inputs.macos_compilation_job_id, 'retry-after:')", run_name)
        self.assertIn("format(':{0}', inputs.macos_compilation_job_id)", run_name)

    def test_private_apple_flutter_sdk_uses_verified_nfs_task_storage(self):
        action = yaml.safe_load(
            (ROOT / '.github/actions/setup-flutter-apple/action.yml').read_text()
        )
        steps = action['runs']['steps']
        prepare = next(
            index for index, step in enumerate(steps)
            if step.get('name') == 'Prepare private Apple scratch before Flutter setup'
        )
        flutter_cache = next(
            index for index, step in enumerate(steps)
            if step.get('name') == 'Prepare the pinned Flutter SDK in the per-job cache'
        )
        self.assertLess(prepare, flutter_cache)
        prepare_step = steps[prepare]
        self.assertEqual(
            prepare_step['if'], "runner.environment == 'self-hosted' && inputs.apple-scratch-job != ''"
        )
        self.assertIn('prepare_apple_jit_scratch.sh "$APPLE_SCRATCH_JOB" 20 nfs-intermediates', prepare_step['run'])
        self.assertIn("format('/Volumes/s/runs/p{0}-{1}-{2}/flutter-sdk'", steps[flutter_cache]['env']['FLUTTER_CACHE_ROOT'])
        setup_path = next(step for step in steps if step.get('name') == 'Add cached Flutter SDK to PATH')
        self.assertIn('/Volumes/s/runs/p{0}-{1}-{2}/flutter-sdk', setup_path['with']['cache-path'])

        build = yaml.safe_load(self._workflow())['jobs']
        for job_name, scratch_job in (('build-ios', 'ios'), ('build-tvos', 'tvos'), ('build-macos', 'macos')):
            setup = next(step for step in build[job_name]['steps'] if step.get('name') == 'Setup Flutter')
            with self.subTest(job=job_name):
                self.assertEqual(setup['with']['apple-scratch-job'], scratch_job)

        ci_jobs = yaml.safe_load((ROOT / '.github/workflows/ci.yml').read_text())['jobs']
        ci_setup = next(step for step in ci_jobs['apple-native-suite']['steps'] if step.get('name') == 'Setup Flutter')
        self.assertEqual(ci_setup['with']['apple-scratch-job'], '${{ matrix.slug }}')

    def test_release_candidate_run_name_includes_store_identity_overrides(self):
        run_name = next(
            line for line in self._workflow().splitlines() if line.startswith('run-name:')
        )
        self.assertIn(
            "inputs.apple_store_identity == '' && '' || format(':apple-store:{0}', inputs.apple_store_identity)",
            run_name,
        )
        self.assertIn(
            "version:{3}{5}:runner-retry-of:{4}",
            run_name,
        )

    def test_android_release_models_follow_device_compatible_delivery_profiles(self):
        gradle = (ROOT / 'android/app/build.gradle.kts').read_text()
        self.assertIn('automotiveMediaBuild -> supportedAndroidLiteRtUnbundledModelGroups', gradle)
        self.assertIn('playAiPacksBuild -> supportedAndroidLiteRtUnbundledModelGroups', gradle)
        self.assertIn('amazonTabletBuild -> setOf("google-tensor", "samsung")', gradle)
        self.assertIn('else -> emptySet()', gradle)

        steps = {
            step.get('name'): step
            for step in yaml.safe_load(self._workflow())['jobs']['android-variant']['steps']
        }
        for name in ('Build signed Amazon Appstore APK', 'Build and verify Fire TV emulator APK'):
            with self.subTest(step=name):
                self.assertEqual(
                    steps[name]['env']['PLEZY_LITERT_UNBUNDLED_MODEL_GROUPS'],
                    'google-tensor,samsung',
                )

    def test_ps5_archive_is_only_uploaded_and_attested_by_linux_x64(self):
        jobs = yaml.safe_load(self._workflow())['jobs']
        ps5 = 'pleazyng-ps5-linux-x64.tar.xz'

        for job_name in ('linux-format', 'linux-format-arm64'):
            steps = {step.get('name'): step for step in jobs[job_name]['steps']}
            x64 = steps['Retain x64 portable packages']
            arm64 = steps['Retain arm64 portable packages']
            with self.subTest(job=job_name):
                self.assertEqual(x64['if'], "${{ matrix.arch == 'x64' && matrix.format == 'portable' }}")
                self.assertIn(ps5, x64['with']['path'])
                self.assertEqual(arm64['if'], "${{ matrix.arch == 'arm64' && matrix.format == 'portable' }}")
                self.assertNotIn(ps5, arm64['with']['path'])

        for job_name in ('build-linux', 'assemble-linux-arm64'):
            steps = {step.get('name'): step for step in jobs[job_name]['steps']}
            x64 = steps['Upload Linux x64 artifacts']
            arm64 = steps['Upload Linux arm64 artifacts']
            generic_attestation = steps['Attest Linux ${{ matrix.arch }} artifacts']
            ps5_attestation = steps['Attest x64 PS5 Linux archive']
            with self.subTest(job=job_name):
                self.assertEqual(x64['if'], "matrix.arch == 'x64'")
                self.assertIn(ps5, x64['with']['path'])
                self.assertEqual(arm64['if'], "matrix.arch == 'arm64'")
                self.assertNotIn(ps5, arm64['with']['path'])
                self.assertNotIn(ps5, generic_attestation['with']['subject-path'])
                self.assertEqual(ps5_attestation['if'], "matrix.arch == 'x64'")
                self.assertEqual(ps5_attestation['with']['subject-path'], ps5)

    def test_apple_and_tv_builds_install_go_before_private_network_compilation(self):
        jobs = yaml.safe_load(self._workflow())['jobs']
        apple = '.github/actions/setup-flutter-apple'
        for job in ('build-ios', 'build-tvos', 'build-macos'):
            self.assertIn('./' + apple, [s.get('uses') for s in jobs[job]['steps']])
        apple_steps = yaml.safe_load((ROOT / apple / 'action.yml').read_text())['runs']['steps']
        tizen = yaml.safe_load((ROOT / '.github/workflows/tizen.yml').read_text())['jobs']['package']
        for steps, consumer in (
            (apple_steps, 'Add cached Flutter SDK to PATH'),
            (jobs['build-webos']['steps'], 'Build and verify the WebOS ARM package'),
            (tizen['steps'], 'Build and inspect signed TV package'),
        ):
            with self.subTest(consumer=consumer):
                go = next(s for s in steps if s.get('uses', '').startswith('actions/setup-go@'))
                self.assertRegex(go['uses'], r'^actions/setup-go@[a-f0-9]{40}$')
                self.assertEqual(go['with']['go-version-file'], 'native/private_network/go.mod')
                self.assertIs(go['with']['cache'], False)
                self.assertLess(steps.index(go), [s.get('name') for s in steps].index(consumer))

    def test_linux_flutter_jobs_install_go_before_native_hooks(self):
        for workflow, consumers in {
            'ci': ('analyze', 'test-shards', 'test-extras', 'linux-native-test', 'linux-packages'),
            'build': ('linux-bundle', 'linux-bundle-arm64', 'android-variant'),
            'tizen': ('validate',),
        }.items():
            jobs = yaml.safe_load((ROOT / '.github/workflows' / f'{workflow}.yml').read_text())['jobs']
            for job in consumers:
                with self.subTest(workflow=workflow, job=job):
                    steps = jobs[job]['steps']
                    go = next(s for s in steps if s.get('uses', '').startswith('actions/setup-go@'))
                    self.assertRegex(go['uses'], r'^actions/setup-go@[a-f0-9]{40}$')
                    self.assertEqual(go['with']['go-version-file'], 'native/private_network/go.mod')
                    self.assertIs(go['with']['cache'], False)
                    flutter = next(s for s in steps if s.get('uses', '').startswith('subosito/flutter-action@'))
                    self.assertLess(steps.index(go), steps.index(flutter))

    def test_windows_build_installs_private_network_go_before_flutter_assets(self):
        workflow = yaml.safe_load(self._workflow())
        steps = workflow['jobs']['build-windows']['steps']
        go = next(step for step in steps if step.get('name') == 'Set up private-network Go toolchain')
        self.assertEqual(go['with']['go-version-file'], 'native/private_network/go.mod')
        self.assertFalse(go['with']['cache'])
        compiler = next(step for step in steps if step.get('name') == 'Set up Windows ARM64 C compiler')
        self.assertEqual(compiler['if'], "matrix.arch == 'arm64'")
        self.assertEqual(compiler['with']['msystem'], 'CLANGARM64')
        self.assertEqual(compiler['with']['install'], '')
        self.assertIn('msys2/setup-msys2@44f5200f40cc9c28b5d3fdc83540783f92d61f5e', compiler['uses'])
        self.assertLess(steps.index(go), steps.index(compiler))
        refresh = next(step for step in steps if step.get('name') == 'Refresh MSYS2 signing keys')
        self.assertEqual(refresh['if'], "matrix.arch == 'arm64'")
        self.assertEqual(refresh['shell'], 'pwsh')
        self.assertIn('msys2 -c', refresh['run'])
        self.assertIn('timeout 90 pacman-key --refresh-keys', refresh['run'])
        install = next(step for step in steps if step.get('name') == 'Install Windows ARM64 C compiler')
        self.assertEqual(install['if'], "matrix.arch == 'arm64'")
        self.assertEqual(install['shell'], 'pwsh')
        self.assertIn('msys2 -c', install['run'])
        self.assertIn('mingw-w64-clang-aarch64-clang', install['run'])
        self.assertLess(steps.index(compiler), steps.index(refresh))
        self.assertLess(steps.index(refresh), steps.index(install))
        expose = next(step for step in steps if step.get('name') == 'Expose ARM64 MinGW Clang to the Go asset hook')
        self.assertEqual(expose['if'], "matrix.arch == 'arm64'")
        self.assertEqual(expose['shell'], 'pwsh')
        self.assertIn(f"steps.{compiler['id']}.outputs.msys2-location", expose['env']['MSYS_ROOT'])
        self.assertIn(r"clangarm64\bin", expose['run'])
        self.assertIn('$bin >> $env:GITHUB_PATH', expose['run'])
        self.assertNotIn('GITHUB_ENV', expose['run'])
        self.assertLess(steps.index(install), steps.index(expose))
        self.assertLess(steps.index(expose), next(i for i, step in enumerate(steps) if step.get('name') == 'Install dependencies'))
        self.assertFalse(any(step.get('name') == 'Use ARM64 Clang for private-network Go assets' for step in steps))

    def test_windows_ci_installs_private_network_go_before_flutter_assets(self):
        workflow = yaml.safe_load((ROOT / '.github/workflows/ci.yml').read_text(encoding='utf-8'))
        steps = workflow['jobs']['windows-native-test']['steps']
        go = next(step for step in steps if step.get('name') == 'Set up private-network Go toolchain')
        self.assertEqual(go['with']['go-version-file'], 'native/private_network/go.mod')
        self.assertFalse(go['with']['cache'])
        compiler = next(step for step in steps if step.get('name') == 'Set up Windows ARM64 C compiler')
        self.assertEqual(compiler['if'], "matrix.arch == 'arm64'")
        self.assertEqual(compiler['with']['msystem'], 'CLANGARM64')
        self.assertEqual(compiler['with']['install'], '')
        self.assertIn('msys2/setup-msys2@44f5200f40cc9c28b5d3fdc83540783f92d61f5e', compiler['uses'])
        self.assertLess(steps.index(go), steps.index(compiler))
        refresh = next(step for step in steps if step.get('name') == 'Refresh MSYS2 signing keys')
        self.assertEqual(refresh['if'], "matrix.arch == 'arm64'")
        self.assertEqual(refresh['shell'], 'pwsh')
        self.assertIn('msys2 -c', refresh['run'])
        self.assertIn('timeout 90 pacman-key --refresh-keys', refresh['run'])
        install = next(step for step in steps if step.get('name') == 'Install Windows ARM64 C compiler')
        self.assertEqual(install['if'], "matrix.arch == 'arm64'")
        self.assertEqual(install['shell'], 'pwsh')
        self.assertIn('msys2 -c', install['run'])
        self.assertIn('mingw-w64-clang-aarch64-clang', install['run'])
        self.assertLess(steps.index(compiler), steps.index(refresh))
        self.assertLess(steps.index(refresh), steps.index(install))
        expose = next(step for step in steps if step.get('name') == 'Expose ARM64 MinGW Clang to the Go asset hook')
        self.assertEqual(expose['if'], "matrix.arch == 'arm64'")
        self.assertEqual(expose['shell'], 'pwsh')
        self.assertIn(f"steps.{compiler['id']}.outputs.msys2-location", expose['env']['MSYS_ROOT'])
        self.assertIn(r"clangarm64\bin", expose['run'])
        self.assertIn('$bin >> $env:GITHUB_PATH', expose['run'])
        self.assertNotIn('GITHUB_ENV', expose['run'])
        self.assertLess(steps.index(install), steps.index(expose))
        self.assertLess(steps.index(expose), next(i for i, step in enumerate(steps) if step.get('name') == 'Install locked Dart dependencies'))
        self.assertLess(steps.index(go), next(i for i, step in enumerate(steps) if step.get('name') == 'Run the vendored Windows preference store tests'))

    def test_play_billing_sandbox_build_is_signed_scoped_and_not_submitted(self):
        workflow = yaml.safe_load(self._workflow())
        dispatch = workflow.get(True, workflow.get('on', {}))['workflow_dispatch']['inputs']
        self.assertIn('play-billing-sandbox', dispatch['mode']['options'])

        android = workflow['jobs']['android-variant']
        self.assertIn('select-runners', android['needs'])
        self.assertIn("needs.select-runners.outputs.linux_x64 == 'private'", android['runs-on'])
        self.assertIn('gha-{0}-{1}-android-variant', android['runs-on'])
        self.assertIn("needs.validate-trusted-ref.outputs.mode == 'play-billing-sandbox' && '[\"play\"]'",
                      android['strategy']['matrix']['variant'])
        steps = {step.get('name'): step for step in android['steps']}
        self.assertEqual(
            steps['Configure Java and Gradle for the private runner proxy']['if'],
            "${{ runner.environment == 'self-hosted' }}",
        )
        self.assertEqual(
            steps['Configure Java and Gradle for the private runner proxy']['run'],
            'python3 scripts/prepare_android_sdk.py proxy',
        )
        rust_launcher = steps['Install pinned Rust launcher for Android runtime staging']
        self.assertIn('rustup_version=1.29.3', rust_launcher['run'])
        self.assertIn('rustup_sha256=b1c8cb14e30889e7e2999e6b69e62d9e9b9ffc0f4df8180564d306d9680e6c55',
                      rust_launcher['run'])
        self.assertIn("matrix.variant != 'automotive'", rust_launcher['if'])
        self.assertLess(android['steps'].index(rust_launcher),
                        android['steps'].index(steps['Build signed Android App Bundle']))
        self.assertIn("play_billing_sandbox == 'true'", steps['Build signed Android App Bundle']['if'])
        self.assertIn("steps.android-signing.outputs.configured == 'true'",
                      steps['Build signed Android App Bundle']['if'])
        bundle_run = steps['Build signed Android App Bundle']['run']
        self.assertIn('TARGET_PLATFORM_ARGS=()', bundle_run)
        self.assertIn('play_billing_sandbox }}" == "true"', bundle_run)
        self.assertIn('TARGET_PLATFORM_ARGS+=(--target-platform=android-arm64,android-x64)', bundle_run)
        self.assertIn('export ORG_GRADLE_PROJECT_pleazyngMilkRustAbis="arm64-v8a,x86_64"', bundle_run)
        gradle = (ROOT / 'android/app/build.gradle.kts').read_text()
        self.assertIn('providers.gradleProperty("pleazyngMilkRustAbis")', gradle)
        self.assertIn('"--architectures", milkRustAbis.joinToString(",")', gradle)
        self.assertIn('"${TARGET_PLATFORM_ARGS[@]}"', bundle_run)

        package = workflow['jobs']['build-android']
        self.assertIn('select-runners', package['needs'])
        self.assertIn('gha-{0}-build-android', package['runs-on'])
        steps = {step.get('name'): step for step in package['steps']}
        self.assertEqual(steps['Verify Play billing sandbox output']['run'], 'test -s pleazyng-android-play.aab')
        self.assertEqual(steps['Attest Play billing sandbox bundle']['with']['subject-path'],
                         'pleazyng-android-play.aab')
        self.assertEqual(steps['Upload Play billing sandbox bundle']['with']['name'],
                         'pleazyng-play-billing-sandbox')
        self.assertIn("inputs.action == 'release'", workflow['jobs']['create-release']['if'])

    def test_android_moonlight_source_archive_uses_versioned_candidate_tag(self):
        workflow = yaml.safe_load(self._workflow())
        step = next(
            step for step in workflow['jobs']['android-variant']['steps']
            if step.get('name') == 'Package pinned Moonlight corresponding source'
        )
        self.assertEqual(
            step['env']['RELEASE_TAG'],
            'v${{ needs.validate-trusted-ref.outputs.version }}',
        )
        self.assertEqual(
            step['env']['APPLICATION_COMMIT'],
            '${{ inputs.recovery_source_sha || needs.validate-trusted-ref.outputs.reuse_source_sha || github.sha }}',
        )

    def test_android_validation_retains_all_automotive_outputs_for_aggregation(self):
        workflow = yaml.safe_load(self._workflow())
        variant_steps = {
            step.get('name'): step
            for step in workflow['jobs']['android-variant']['steps']
        }
        package_steps = {
            step.get('name'): step
            for step in workflow['jobs']['build-android']['steps']
        }
        required = (
            'pleazyng-automotive-music.apk',
            'pleazyng-amazon-automotive.apk',
            'pleazyng-amazon-automotive-provenance.json',
        )
        with self.subTest(step='Retain Automotive validation APK'):
            path = variant_steps['Retain Automotive validation APK']['with']['path']
            for filename in required:
                self.assertIn(filename, path)
        with self.subTest(step='Verify validation outputs'):
            verify = package_steps['Verify validation outputs']['run']
            for filename in required:
                self.assertIn(filename, verify)
        automotive_manifest = variant_steps['Build and verify Automotive audio APK']['run']
        self.assertIn(
            "uses-feature-not-required: name='android.hardware.microphone'",
            automotive_manifest,
        )

    def test_release_assembly_moonlight_source_uses_checked_out_product_commit(self):
        workflow = yaml.safe_load(self._workflow())
        step = next(
            step for step in workflow['jobs']['create-release']['steps']
            if step.get('name') == 'Ensure the Android Moonlight source archive is available'
        )
        self.assertEqual(
            step['env']['APPLICATION_COMMIT'],
            '${{ needs.validate-trusted-ref.outputs.android_source_sha || inputs.recovery_source_sha || github.sha }}',
        )

    def test_full_release_runner_retry_keeps_the_broker_admitted_run_name(self):
        workflow = self._workflow()
        run_name = next(line for line in workflow.splitlines() if line.startswith('run-name:'))
        self.assertIn("inputs.action == 'release' && format('action:{0}:pool:{1}:tag:v{2}'", run_name)
        self.assertNotIn("format('action:release:pool:{0}:tag:v{1}:runner-retry-of:{2}'", run_name)
        validate = yaml.safe_load(workflow)['jobs']['validate-trusted-ref']
        self.assertEqual(validate['permissions'].get('checks'), 'read')
        request = next(step['run'] for step in validate['steps']
                       if step.get('name') == 'Resolve release request')
        self.assertIn('retry-after:[1-9][0-9]*', request)
        self.assertIn('Recovery retry identity requires a valid failed run', request)
        self.assertIn('Hosted full-release retry requires the exact frozen candidate', request)
        verify = next(step for step in validate['steps']
                      if step.get('name') == 'Verify hosted Apple runner-acquisition retry source')
        self.assertEqual(verify['env']['CANDIDATE_REF'], '${{ inputs.candidate_ref }}')
        self.assertIn('--candidate-ref "$CANDIDATE_REF"', verify['run'])
        self.assertIn('verify_tvos_runner_acquisition.py', verify['run'])

    def test_macos_signing_handles_empty_optional_flag_arrays_under_nounset(self):
        workflow = yaml.safe_load(self._workflow())
        signing = next(
            step['run'] for step in workflow['jobs']['build-macos']['steps']
            if step.get('name') == 'Sign Application'
        )
        self.assertIn('macos_architecture_packages.py" sign', signing)
        signing = (ROOT / 'scripts/apple/sign_release_app.sh').read_text()
        safe_expansion = '${preserve[@]+"${preserve[@]}"}'
        self.assertEqual(signing.count(safe_expansion), 2)

    def test_store_entitlement_preflight_does_not_block_unsigned_ios_build(self):
        workflow = yaml.safe_load(self._workflow())
        jobs = workflow['jobs']
        preflight = jobs['preflight-ios-store-signing']
        self.assertIn('capture-candidate', preflight['needs'])
        self.assertIn('select-runners', preflight['needs'])
        self.assertIn('validate-trusted-ref', preflight['needs'])
        self.assertIn('always()', preflight['if'])
        self.assertIn('inputs.include_apple_store_build', preflight['if'])
        self.assertIn('ios_store_signing_ready', preflight['outputs'])
        self.assertIn("needs.validate-trusted-ref.outputs.tvos_runner_pool == 'private'", preflight['runs-on'])
        steps = {step.get('id'): step for step in preflight['steps']}
        verify = steps['ios-store-preflight']
        self.assertTrue(verify['continue-on-error'])
        self.assertIn('scripts/preflight_ios_store_profile.py', verify['run'])
        ios = jobs['build-ios']
        self.assertIn('preflight-ios-store-signing', ios['needs'])
        self.assertNotIn("needs.preflight-ios-store-signing.result == 'success'", ios['if'])
        self.assertIn("needs.select-runners.outputs.macos_arm64 == 'private'", ios['runs-on'])
        self.assertIn("needs.select-runners.outputs.macos_arm64 == 'unavailable'", next(
            step['if'] for step in ios['steps'] if step.get('name') == 'Require available runner capacity'))
        self.assertIn('select-runners', ios['needs'])
        steps = {step.get('name'): step for step in ios['steps']}
        signing = steps['Configure optional iOS App Store signing']
        self.assertIn('needs.preflight-ios-store-signing.outputs.ios_store_signing_ready', signing['env']['IOS_STORE_PREFLIGHT_RESULT'])
        self.assertIn('IOS_STORE_PREFLIGHT_RESULT', signing['run'])
        self.assertIn('unsigned developer IPA', signing['run'])
        self.assertIn('steps.ios-signing.outputs.configured', steps['Validate iOS App Store provisioning entitlements']['if'])
        self.assertTrue(steps['Validate iOS App Store provisioning entitlements']['continue-on-error'])
        self.assertIn('steps.ios-store-entitlements.outcome', steps['Build signed iOS App Store IPA']['if'])
        self.assertTrue(steps['Build signed iOS App Store IPA']['continue-on-error'])
        self.assertIn('Report optional Apple Store delivery status', {step.get('name') for step in jobs['create-release']['steps']})

    def test_tvos_store_profiles_are_refreshed_from_apple_api_before_signing(self):
        workflow = yaml.safe_load(self._workflow())
        steps = {step.get('name'): step for step in workflow['jobs']['build-tvos']['steps']}
        prepare = steps['Prepare active tvOS App Store profiles']
        self.assertIn("include_apple_store_build == 'true'", prepare['if'])
        self.assertIn('APPLE_API_PRIVATE_KEY', prepare['env'])
        self.assertIn('--prepare-tvos-store-profiles', prepare['run'])
        tools = steps['Check out workflow-pinned Apple signing tools']
        self.assertEqual(tools['with']['ref'], '${{ github.sha }}')
        self.assertIn('scripts', tools['with']['sparse-checkout'])
        self.assertIn('PLEAZYNG_APPLE_SOURCE_ROOT', prepare['env'])
        self.assertIn('apple-profile-tools/scripts/build_apple_store_archive.py', prepare['run'])
        build = steps['Build signed tvOS App Store IPA']
        self.assertIn('apple-profile-tools/scripts/build_apple_store_archive.py', build['run'])
        self.assertIn('PLEAZYNG_APPLE_SOURCE_ROOT', build['env'])
        self.assertIn('PYTHONPATH', build['env'])
        self.assertLess(list(steps).index('Check out workflow-pinned Apple signing tools'),
                        list(steps).index('Build signed tvOS App Store IPA'))
        self.assertIn('Retain public tvOS profile bootstrap receipt', steps)
        signing = steps['Configure optional tvOS App Store signing']['env']
        self.assertNotIn('TVOS_PROVISIONING_PROFILE_BASE64', signing)
        self.assertNotIn('TVOS_TOPSHELF_PROVISIONING_PROFILE_BASE64', signing)

    def test_sherpa_cocoapods_diagnostic_uses_the_real_script_not_appledouble_sidecars(self):
        action = APPLE_NATIVE_ACTION.read_text(encoding="utf-8")
        diagnostic = action.split(
            "    - name: Diagnose iOS torrent CocoaPods integration\n", 1
        )[1].split("\n    - name:", 1)[0]

        self.assertIn(
            'copy_script = sherpa_support / "sherpa_onnx_ios-xcframeworks.sh"',
            diagnostic,
        )
        self.assertIn("if not copy_script.is_file():", diagnostic)
        self.assertIn('"SherpaOnnxC.xcframework" in contents', diagnostic)
        self.assertNotIn("glob(*xcframeworks.sh)", diagnostic)

    def test_append_only_apple_recovery_skips_unrelated_core_assembly_steps(self):
        workflow = yaml.safe_load(self._workflow())
        steps = workflow['jobs']['create-release']['steps']
        core_steps = {
            'Ensure the Android Moonlight source archive is available',
            'Give the WebOS checksum manifest a unique release filename',
            'Verify and archive Tizen tester handoff',
            'Package native Windows ARM64 portable archive',
            'Verify AppImage update contracts before publication',
            'Require every release platform before publication',
            'Generate WinGet manifest bundle',
            'Generate appcast.xml',
            'Generate release SHA-256 checksums',
            'Collect release files',
        }
        for step in steps:
            if step.get('name') in core_steps:
                with self.subTest(step=step['name']):
                    self.assertIn("steps.release-mode.outputs.append_only != 'true'", step.get('if', ''))
        product_checkout = next(step for step in steps
                                if step.get('with', {}).get('path') == 'product-source')
        self.assertEqual(product_checkout['if'], "${{ steps.release-mode.outputs.append_only != 'true' }}")
        for name in ('Prepare append-only Apple Store recovery assets',
                     'Attest append-only Apple Store recovery assets',
                     'Append signed Apple assets without replacing existing release assets'):
            step = next(step for step in steps if step.get('name') == name)
            self.assertIn("steps.release-mode.outputs.append_only == 'true'", step.get('if', ''))

        changed = self._workflow().replace(
            "if: ${{ steps.release-mode.outputs.append_only != 'true' }}\n        id: moonlight-source",
            "if: ${{ success() }}\n        id: moonlight-source",
            1,
        )
        self.assertNotEqual(changed, self._workflow())
        result = self._run(changed)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("append-only Apple recovery must skip core-only step", result.stderr)

    def test_frozen_apple_recovery_accepts_one_run_per_distinct_platform_only(self):
        workflow = yaml.safe_load(self._workflow())
        steps = workflow['jobs']['create-release']['steps']
        recovery_step = next(step for step in steps if step.get('name') == 'Recover verified platform artifacts')
        patterns = re.findall(r'if \[\[ "\$REPAIRED_RUN" =~ (.+?) \]\]; then', recovery_step['run'])
        pattern = next((value for value in patterns if value.startswith('^tvos:')), None)
        self.assertIsNotNone(pattern)
        self.assertEqual(pattern, r'^tvos:([1-9][0-9]*),ios:([1-9][0-9]*)$')
        for value in ('tvos:84,ios:84', 'tvos:84,ios:85'):
            self.assertIsNotNone(re.fullmatch(pattern, value))
        for value in ('tvos:84,tvos:85', 'ios:84,ios:85', 'ios:84,tvos:85',
                      'tvos:84,ios:85,ios:86', 'tvos:0,ios:85'):
            with self.subTest(value=value):
                self.assertIsNone(re.fullmatch(pattern, value))
        self.assertIn('--tvos-run "${BASH_REMATCH[1]}"', recovery_step['run'])
        self.assertIn('--ios-run "${BASH_REMATCH[2]}"', recovery_step['run'])

    def test_release_assembly_unpacks_unsigned_ios_run_identity(self):
        workflow = yaml.safe_load(self._workflow())
        steps = workflow['jobs']['create-release']['steps']
        recovery_step = next(step for step in steps if step.get('name') == 'Recover verified platform artifacts')
        run = recovery_step['run']
        ios_developer_case = 'if [[ "$REPAIRED_RUN" =~ ^ios-developer:([1-9][0-9]*)$ ]]; then'
        self.assertIn(ios_developer_case, run)
        self.assertIn('options+=(--ios-developer-run "${BASH_REMATCH[1]}")', run)
        self.assertLess(run.index(ios_developer_case), run.index('elif [[ -n "$PACKAGING_SHA" ]]'))

    def test_profile_preflight_cannot_leave_trusted_route_or_break_candidate_scoped_serialization(self):
        original = self._workflow()
        begin = original.index('  apple-signing-preflight:\n')
        end = original.index('  capture-candidate:\n', begin)
        job = original[begin:end]
        for invalid in (job.replace("github.ref == 'refs/heads/main'", 'true'),
                        job.replace('macos-26-intel', 'ubuntu-24.04'),
                        job.replace('timeout-minutes: 10', 'timeout-minutes: 100'),
                        job.replace('--verify-ios-profile --public-report', '--platform ios'),
                        job.replace('          IOS_PROVISIONING_PROFILE_BASE64: ${{ secrets.IOS_PROVISIONING_PROFILE_BASE64 }}\n', ''),
                        job.replace("inputs.action == 'apple-signing-preflight'", "inputs.action == 'apple-signing-preflight' || true"),
                        job + '      - run: xcodebuild build\n'):
            with self.subTest(invalid=invalid):
                result = self._run(original[:begin] + invalid + original[end:])
                self.assertNotEqual(result.returncode, 0)
                self.assertIn('iOS profile preflight must stay separate', result.stderr)
        for group in ('pleazyng-core-release-v2', 'pleazyng-versioned-release-{0}',
                      'pleazyng-candidate-build-v2'):
            with self.subTest(group=group):
                changed = original.replace(f"'{group}'", "github.run_id")
                self.assertNotEqual(changed, original)
                self.assertNotEqual(self._run(changed).returncode, 0)

    def test_ios_steam_preparation_retries_network_failure_and_stops_at_bound(self):
        step = next(step for step in yaml.safe_load(self._workflow())['jobs']['build-ios']['steps']
                    if step.get('name') == 'Prepare pinned iOS Steam sources before Xcode')
        self.assertEqual(step['working-directory'], '${{ env.PLEZYNG_APPLE_WORKSPACE }}')
        with tempfile.TemporaryDirectory(prefix='ios-steam-prefetch-') as directory:
            root = Path(directory)
            tools = root / 'tools'
            tools.mkdir()
            script = tools / 'python3'
            script.write_text(f'#!{sys.executable}\n' + '''import json, os, pathlib, sys
p = pathlib.Path(os.environ['CALLS'])
calls = json.loads(p.read_text()) if p.exists() else []
calls.append({'cwd': os.getcwd(), 'args': sys.argv[1:]})
p.write_text(json.dumps(calls))
sys.exit(1 if len(calls) <= int(os.environ['FAIL_UNTIL']) else 0)
''')
            script.chmod(0o700)
            sleep = tools / 'sleep'
            sleep.write_text('#!/bin/sh\nexit 0\n')
            sleep.chmod(0o700)
            for failures, expected_calls, success in [(0, 1, True), (2, 3, True), (3, 3, False)]:
                calls = root / f'calls-{failures}.json'
                result = subprocess.run(['bash', '-c', step['run']], cwd=root,
                                        env={**os.environ, 'PATH': str(tools) + os.pathsep + os.environ['PATH'],
                                             'CALLS': str(calls), 'FAIL_UNTIL': str(failures)},
                                        capture_output=True, text=True)
                self.assertEqual(result.returncode == 0, success, result.stderr)
                observed = json.loads(calls.read_text())
                self.assertEqual(len(observed), expected_calls)
                self.assertTrue(all(call == {'cwd': str(root), 'args': ['scripts/games/prepare_steam.py']}
                                    for call in observed))

    def test_ios_steam_preparation_cannot_be_skipped_or_use_original_checkout(self):
        original = self._workflow()
        start = original.index('      - name: Prepare pinned iOS Steam sources before Xcode\n')
        end = original.index('      - name: Refresh pinned mpv Swift packages\n', start)
        step = original[start:end]
        for invalid in [step.replace('        working-directory:', '        if: false\n        working-directory:'),
                        step.replace('${{ env.PLEZYNG_APPLE_WORKSPACE }}', '${{ github.workspace }}'),
                        step.replace('timeout-minutes: 15', 'timeout-minutes: 150'),
                        step.replace('for attempt in 1 2 3;', 'for attempt in 1 2 3 4;')]:
            with self.subTest(invalid=invalid):
                result = self._run(original[:start] + invalid + original[end:])
                self.assertNotEqual(result.returncode, 0)
                self.assertIn('non-Store iOS builds must prepare pinned Steam sources', result.stderr)

    def test_ios_swiftpm_retries_transport_errors_without_retrying_checksum_failures(self):
        workflow = yaml.safe_load(self._workflow())
        step = next(step for step in workflow['jobs']['build-ios']['steps']
                    if step.get('name') == 'Refresh pinned mpv Swift packages')
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / 'scripts').mkdir()
            resolver = root / 'scripts/refresh_apple_spm.sh'
            resolver.write_text(
                '#!/bin/sh\n'
                'printf "%s\\n" "$*" >> "$CALLS"\n'
                'test "$(wc -l < "$CALLS")" -gt "$FAIL_UNTIL" && exit 0\n'
                'printf "%s\\n" "$FAILURE" >&2\n'
                'exit 1\n'
            )
            resolver.chmod(0o700)
            sleep = root / 'sleep'
            sleep.write_text('#!/bin/sh\nexit 0\n')
            sleep.chmod(0o700)
            transport = 'failed downloading Libfribidi: downloadError("Could not connect to the server.")'
            for failure, fail_until, attempts, success in (
                (transport, 1, 2, True), (transport, 3, 3, False), ('checksum does not match', 1, 1, False),
                (transport + '\nchecksum does not match', 1, 1, False),
            ):
                with self.subTest(failure=failure, fail_until=fail_until):
                    calls = root / 'calls'
                    calls.write_text('')
                    env = {**os.environ, 'PATH': f'{root}{os.pathsep}{os.environ["PATH"]}',
                           'RUNNER_TEMP': str(root), 'CALLS': str(calls), 'FAILURE': failure,
                           'FAIL_UNTIL': str(fail_until)}
                    result = subprocess.run(['bash', '-c', step['run']], cwd=root, env=env,
                                            capture_output=True, text=True)
                    self.assertEqual(result.returncode == 0, success, result.stderr)
                    self.assertEqual(calls.read_text().splitlines(), ['ios'] * attempts)

    def test_recovery_builds_must_evaluate_after_skipped_capture_ancestors(self):
        original = self._workflow()
        for prefix in ("always() && ", "!cancelled() && ", "needs.validate-trusted-ref.result == 'success' && "):
            changed = original.replace(prefix, '')
            self.assertNotEqual(changed, original)
            self.assertNotEqual(self._run(changed).returncode, 0)

    def test_apple_architecture_and_public_source_credit_cannot_be_removed(self):
        original = self._workflow()
        for old, new in [('ARCHS = arm64', 'ARCHS = arm64 arm64e'),
                         ('cat UPSTREAM_ATTRIBUTION.md >> release-notes.md', 'true'),
                         ('"$COMPILE_SOURCE_SHA"', '"$GITHUB_SHA"')]:
            with self.subTest(removed=old):
                changed = original.replace(old, new)
                self.assertNotEqual(changed, original)
                result = self._run(changed)
                self.assertNotEqual(result.returncode, 0)

    def test_linux_runtime_cannot_skip_registered_tests_or_unavailable_entropy(self):
        ci_path = ROOT / '.github/workflows/ci.yml'
        original = Path.read_text
        ci = original(ci_path, encoding='utf-8')
        variants = [ci.replace('            music_dual_core_test \\\n', ''),
                    ci.replace('      - name: Run Linux native reliability tests\n',
                               '      - name: Run Linux native reliability tests\n        if: false\n')]
        for invalid in variants:
            self.assertNotEqual(invalid, ci)

            def read(path, *args, **kwargs):
                return invalid if path == ci_path else original(path, *args, **kwargs)

            errors = io.StringIO()
            with patch.object(Path, 'read_text', read), patch.object(sys, 'argv', [str(CHECKER)]), \
                    redirect_stderr(errors), self.assertRaises(SystemExit) as result:
                runpy.run_path(str(CHECKER), run_name='__main__')
            self.assertEqual(result.exception.code, 1)
            self.assertIn('Linux native', errors.getvalue())

    def test_captured_release_cannot_skip_qualified_source_or_inherit_ci_secrets(self):
        original = self._workflow()
        variants = [original.replace("needs.release-ci.result == 'success'", "needs.release-ci.result == 'skipped'"),
                    original.replace('  validate-trusted-ref:\n    name: Validate release request\n    needs: [capture-candidate, freeze-requalified-source]\n',
                                     '  validate-trusted-ref:\n    name: Validate release request\n    needs: freeze-qualified-source\n'),
                    original.replace("needs.freeze-requalified-source.result == 'success'", 'true'),
                    original.replace('    uses: ./.github/workflows/ci.yml\n',
                                     '    uses: ./.github/workflows/ci.yml\n    secrets: inherit\n')]
        for workflow in variants:
            with self.subTest(workflow=workflow[:20]):
                self.assertNotEqual(workflow, original)
                result = self._run(workflow)
                self.assertNotEqual(result.returncode, 0)

    def test_ios_recovery_cannot_skip_fresh_success_or_locked_pods(self):
        original = self._workflow()
        skipped = original.replace("inputs.rebuild_ios && needs.build-ios.result == 'success'",
                                   "inputs.rebuild_ios && needs.build-ios.result == 'skipped'")
        unstaged = original.replace('pod install --deployment', 'pod install')
        for workflow in (skipped, unstaged):
            with self.subTest(skipped=workflow is skipped):
                result = self._run(workflow)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("iOS recovery must stage", result.stderr)

    def test_tvos_recovery_rejects_incompatible_host_and_missing_fresh_success(self):
        original = self._workflow()
        start = original.index("  build-tvos:\n")
        end = original.index("  build-macos:\n", start)
        incompatible = (original[:start] + original[start:end].replace("|| 'xcode-27' }}", "|| 'macos-26-intel' }}")
                        + original[end:])
        skipped = original.replace("inputs.rebuild_tvos && needs.build-tvos.result == 'success'",
                                   "inputs.rebuild_tvos && needs.build-tvos.result == 'skipped'")
        for workflow in (incompatible, skipped):
            with self.subTest(workflow=workflow is incompatible):
                self.assertNotEqual(workflow, original)
                result = self._run(workflow)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("tvOS AOT recovery", result.stderr)

    def _run(
        self,
        workflow: str,
        action: str | None = None,
        cmake: str | None = None,
        mpv_downloader: str | None = None,
    ) -> subprocess.CompletedProcess[str]:
        with tempfile.TemporaryDirectory(prefix="plezy-build-workflow-test-") as directory:
            # The checker resolves Windows bootstrap files and native CMake
            # sources beside the workflow, so the fixture mirrors them.
            github = Path(directory) / ".github"
            fixture = github / "workflows/build.yml"
            fixture.parent.mkdir(parents=True)
            fixture.write_text(workflow, encoding="utf-8")
            bootstrap = github / "actions/setup-flutter-git/action.yml"
            bootstrap.parent.mkdir(parents=True)
            bootstrap.write_text(action if action is not None else self._action(), encoding="utf-8")
            cmake_fixture = Path(directory) / "windows/CMakeLists.txt"
            cmake_fixture.parent.mkdir(parents=True)
            cmake_fixture.write_text(cmake if cmake is not None else self._cmake(), encoding="utf-8")
            downloader_fixture = Path(directory) / "windows/tool/download-pinned-mpv.ps1"
            downloader_fixture.parent.mkdir(parents=True)
            downloader_fixture.write_text(
                (
                    mpv_downloader
                    if mpv_downloader is not None
                    else WINDOWS_MPV_DOWNLOADER.read_text(encoding="utf-8")
                ),
                encoding="utf-8",
            )
            (Path(directory) / "mpv-build.lock.json").write_text(
                MPV_BUILD_LOCK.read_text(encoding="utf-8"),
                encoding="utf-8",
            )
            simdutf_downloader_fixture = (
                Path(directory) / "windows/tool/download-pinned-simdutf.ps1"
            )
            simdutf_downloader_fixture.write_text(
                WINDOWS_SIMDUTF_DOWNLOADER.read_text(encoding="utf-8"),
                encoding="utf-8",
            )
            winsparkle_downloader_fixture = (
                Path(directory) / "windows/tool/download-pinned-winsparkle.ps1"
            )
            winsparkle_downloader_fixture.write_text(
                WINDOWS_WINSPARKLE_DOWNLOADER.read_text(encoding="utf-8"),
                encoding="utf-8",
            )
            sdl3_downloader_fixture = Path(directory) / "windows/tool/download-pinned-sdl3.ps1"
            sdl3_downloader_fixture.write_text(
                WINDOWS_SDL3_DOWNLOADER.read_text(encoding="utf-8"),
                encoding="utf-8",
            )
            torrent_dependencies_downloader_fixture = (
                Path(directory) / "windows/tool/download-pinned-torrent-dependencies.ps1"
            )
            torrent_dependencies_downloader_fixture.write_text(
                WINDOWS_TORRENT_DEPENDENCIES_DOWNLOADER.read_text(encoding="utf-8"),
                encoding="utf-8",
            )
            lock_fixture = Path(directory) / "windows/tool/build-toolchain.lock.json"
            lock_fixture.write_text(
                WINDOWS_TOOLCHAIN_LOCK.read_text(encoding="utf-8"),
                encoding="utf-8",
            )
            torrent_cmake_fixture = (
                Path(directory) / "packages/plezy_torrent/src/CMakeLists.txt"
            )
            torrent_cmake_fixture.parent.mkdir(parents=True)
            torrent_cmake_fixture.write_text(
                PLEZY_TORRENT_CMAKE.read_text(encoding="utf-8"),
                encoding="utf-8",
            )
            steam_cmake_fixture = (
                Path(directory) / "native/games/steam/CMakeLists.txt"
            )
            steam_cmake_fixture.parent.mkdir(parents=True)
            steam_cmake_fixture.write_text(
                STEAM_CMAKE.read_text(encoding="utf-8"),
                encoding="utf-8",
            )
            return subprocess.run(
                [sys.executable, str(CHECKER), str(fixture)],
                cwd=ROOT,
                check=False,
                capture_output=True,
                text=True,
            )

    def _workflow(self) -> str:
        return WORKFLOW.read_text(encoding="utf-8")

    def _action(self) -> str:
        return SETUP_FLUTTER_GIT.read_text(encoding="utf-8")

    def _cmake(self) -> str:
        return WINDOWS_CMAKE.read_text(encoding="utf-8")

    def _mutate_signer(self, old: str, new: str) -> str:
        prefix, signing = self._workflow().split("      - name: Sign installer for WinSparkle (EdDSA)\n", 1)
        changed = signing.replace(old, new, 1)
        self.assertNotEqual(changed, signing, "signer mutation must match")
        return prefix + "      - name: Sign installer for WinSparkle (EdDSA)\n" + changed

    def test_apple_native_tests_preserve_architecture_and_asset_compatible_toolchains(self):
        ci_path = ROOT / '.github/workflows/ci.yml'
        original = Path.read_text
        ci = original(ci_path, encoding='utf-8')
        job_match = re.search(
            r"(?ms)^  apple-native-suite:\n.*?(?=^  [A-Za-z0-9_-]+:\n|\Z)", ci
        )
        self.assertIsNotNone(job_match)
        apple_job = job_match.group(0)
        changes = [
            ("|| 'xcode-27'", "|| 'macos-26-intel'"),
            ("|| 'xcode-27'", "|| 'macos-15'"),
            ("needs.select-runners.outputs.macos_arm64 == 'private' && ", ""),
            ('"ng-main-run-{0}",', ''),
            ('"gha-{0}-apple-native-test-macos"', '"gha-apple-native-test-macos"'),
            ("hosted-xcode-version: '27.x'", "hosted-xcode-version: '26.3'"),
            ('test "$(uname -m)" = arm64', 'true'),
        ]
        for before, after in changes:
            with self.subTest(before=before, after=after):
                # Restrict mutations to this native test job so earlier
                # formatting jobs cannot mask the Apple architecture check.
                invalid_job = apple_job.replace(before, after, 1)
                invalid = ci[:job_match.start()] + invalid_job + ci[job_match.end():]
                self.assertNotEqual(invalid, ci)
                def read(path, *args, **kwargs):
                    return invalid if path == ci_path else original(path, *args, **kwargs)
                errors = io.StringIO()
                with patch.object(Path, 'read_text', read), patch.object(sys, 'argv', [str(CHECKER)]):
                    with redirect_stderr(errors), self.assertRaises(SystemExit) as result:
                        runpy.run_path(str(CHECKER), run_name='__main__')
                self.assertEqual(result.exception.code, 1)
                self.assertIn('Apple native qualification', errors.getvalue())

    def test_ios_compatibility_launch_uses_only_the_exact_tested_ios_checkpoint(self):
        ci_path = ROOT / '.github/workflows/ci.yml'
        original = Path.read_text
        ci = original(ci_path, encoding='utf-8')
        changes = [
            ('group: xcode-hosted-${{ github.run_id }}-hosted',
             'group: xcode-qualification-${{ github.run_id }}-hosted'),
            ('    needs: apple-native-ios-suite\n'
             '    concurrency:\n'
             '      group: xcode-hosted-${{ github.run_id }}-hosted\n'
             '      queue: max\n'
             '    runs-on: macos-26',
             '    needs: apple-native-suite\n'
             '    concurrency:\n'
             '      group: xcode-hosted-${{ github.run_id }}-hosted\n'
             '      queue: max\n'
             '    runs-on: macos-26'),
            ('--workflow-sha "$PRODUCT_SOURCE_SHA"', '--workflow-sha "$GITHUB_SHA"'),
            ('--require-installed-runtime', ''),
            ('test "$IOS_COMPATIBILITY_RESULT" = success', 'test "$IOS_COMPATIBILITY_RESULT" = skipped'),
        ]
        for before, after in changes:
            with self.subTest(before=before):
                invalid = ci.replace(before, after, 1)
                self.assertNotEqual(invalid, ci, 'compatibility mutation must match')

                def read(path, *args, **kwargs):
                    return invalid if path == ci_path else original(path, *args, **kwargs)

                errors = io.StringIO()
                with patch.object(Path, 'read_text', read), patch.object(sys, 'argv', [str(CHECKER)]):
                    with redirect_stderr(errors), self.assertRaises(SystemExit) as result:
                        runpy.run_path(str(CHECKER), run_name='__main__')
                self.assertEqual(result.exception.code, 1)
                self.assertIn('compatibility', errors.getvalue().lower())

    def test_hosted_ios_suite_cannot_pass_without_uploading_its_checkpoint(self):
        action_path = APPLE_NATIVE_ACTION
        original = Path.read_text
        action = original(action_path, encoding='utf-8')
        invalid = action.replace(
            '      run: test -n "$IOS_COMPATIBILITY_ARTIFACT_ID"',
            '      run: true',
            1,
        )
        self.assertNotEqual(invalid, action)

        def read(path, *args, **kwargs):
            return invalid if path == action_path else original(path, *args, **kwargs)

        errors = io.StringIO()
        with patch.object(Path, 'read_text', read), patch.object(sys, 'argv', [str(CHECKER)]):
            with redirect_stderr(errors), self.assertRaises(SystemExit) as result:
                runpy.run_path(str(CHECKER), run_name='__main__')
        self.assertEqual(result.exception.code, 1)
        self.assertIn('Deferred iOS compatibility', errors.getvalue())

    def test_locked_root_signer_passes(self) -> None:
        result = self._run(self._workflow())

        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("architecture matrix checks passed", result.stdout)

    def test_webos_link_exception_requires_its_exact_change_verifier(self) -> None:
        workflow = self._workflow()
        command = 'python3 scripts/verify_webos_link_patch.py "$release_commit" "$GITHUB_SHA"'
        self.assertIn(command, workflow)
        result = self._run(workflow.replace(command, ':', 1))
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('immutable ancestors', result.stderr)

    def test_assembly_checkout_must_include_transitive_script_imports(self) -> None:
        workflow = self._workflow()
        start = workflow.index("  create-release:\n")
        prefix, release = workflow[:start], workflow[start:]
        result = self._run(prefix + release.replace(
            '            scripts/**\n', '            scripts/recover_release_platforms.py\n', 1))
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('sparse checkout', result.stderr)

    def test_store_msix_cannot_reuse_unlocked_direct_payload(self) -> None:
        workflow = self._workflow()
        result = self._run(workflow.replace('-X64BuildDir "build-store-x64"', '-X64BuildDir "build-x64"', 1))
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('separate trial/IAP payloads', result.stderr)

    def test_windows_recovery_rebuilds_the_msix_from_fresh_store_payloads(self) -> None:
        workflow = self._workflow()
        gate = "(inputs.reuse_platform_run_id == '' || inputs.reuse_repaired_run_id == 'windows-rebuild')"
        prefix, windows_msix = workflow.split("  windows-msix:\n", 1)
        self.assertIn(gate, windows_msix)

        changed = prefix + "  windows-msix:\n" + windows_msix.replace(
            gate, "inputs.reuse_platform_run_id == ''", 1
        )
        result = self._run(changed)

        self.assertNotEqual(result.returncode, 0)
        self.assertIn('Windows packaging must run after optional skipped ancestors', result.stderr)

    def test_msix_arm64_does_not_widen_the_direct_installer(self) -> None:
        workflow = self._workflow()
        original = 'run: .\\windows\\build-installer.ps1 -X64BuildDir "build-x64"'
        self.assertIn(original, workflow)
        result = self._run(workflow.replace(original, original + ' -Arm64BuildDir "build-store-arm64"', 1))
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('installer and Chocolatey packages remain x64', result.stderr)

    def test_recovery_requires_source_verification_and_public_provenance(self) -> None:
        for original in ("--download artifacts", "needs.validate-trusted-ref.outputs.reuse_source_sha != ''",
                         "needs.validate-trusted-ref.outputs.android_source_sha != ''",
                         "needs.validate-trusted-ref.outputs.webos_source_sha != ''"):
            with self.subTest(original=original):
                changed = self._workflow().replace(original, "REMOVED", 1)
                result = self._run(changed)
                self.assertNotEqual(result.returncode, 0)
                expected = (
                    "Stable tags and platform builds must remain gated"
                    if original == "needs.validate-trusted-ref.outputs.reuse_source_sha != ''"
                    else "platform artifact recovery must verify"
                )
                self.assertIn(expected, result.stderr)

    def test_apple_release_jobs_require_utf8_locale(self) -> None:
        workflow = self._workflow()
        self.assertIn("      LANG: en_US.UTF-8\n", workflow)
        workflow = workflow.replace("      LANG: en_US.UTF-8\n", "", 1)

        result = self._run(workflow)

        self.assertNotEqual(result.returncode, 0)
        self.assertIn(
            "build-ios must use a UTF-8 locale for CocoaPods and Ruby",
            result.stderr,
        )

    def test_macos_release_build_uses_flutter_xcode_signing_overrides(self) -> None:
        workflow = self._workflow()
        mutations = (
            (
                "flutter build macos --release",
                "flutter build macos --release --no-codesign",
            ),
            (
                'FLUTTER_XCODE_CODE_SIGNING_ALLOWED: "NO"',
                'FLUTTER_XCODE_CODE_SIGNING_ALLOWED: "YES"',
            ),
            (
                'FLUTTER_XCODE_CODE_SIGNING_REQUIRED: "NO"',
                'FLUTTER_XCODE_CODE_SIGNING_REQUIRED: "YES"',
            ),
            (
                'FLUTTER_XCODE_CODE_SIGNING_IDENTITY: ""',
                'FLUTTER_XCODE_CODE_SIGNING_IDENTITY: "-"',
            ),
        )
        for original, mutated in mutations:
            with self.subTest(original=original):
                self.assertIn(original, workflow, f"missing macOS setting: {original}")
                changed = workflow.replace(original, mutated, 1)
                result = self._run(changed)

                self.assertNotEqual(result.returncode, 0)
                self.assertIn(
                    "macOS release build must use Flutter's Xcode build-setting overrides",
                    result.stderr,
                )

    def test_macos_signing_route_and_bounded_build_timeouts_are_enforced(self) -> None:
        workflow = self._workflow()
        start = workflow.index("  build-macos:\n")
        end = workflow.index("  build-windows:\n", start)
        macos = workflow[start:end]
        route = "needs.select-runners.outputs.macos_arm64 == 'private' && fromJSON(format("
        self.assertIn(route, macos)
        self.assertIn("timeout-minutes: 240", macos)
        self.assertIn("timeout-minutes: 150", macos)

        mutations = (
            (
                "needs.select-runners.outputs.macos_arm64 == 'private'",
                "needs.select-runners.outputs.macos_arm64 != 'private'",
                "the Apple route must honor explicit pool requirements and exact-run capacity selection",
            ),
            (
                "timeout-minutes: 240",
                "timeout-minutes: 360",
                "Apple package jobs and the macOS MilkRust and compile steps must have explicit bounded timeouts",
            ),
            (
                "timeout-minutes: 150",
                "timeout-minutes: 360",
                "Apple package jobs and the macOS MilkRust and compile steps must have explicit bounded timeouts",
            ),
            (
                "timeout-minutes: 35",
                "timeout-minutes: 360",
                "Apple package jobs and the macOS MilkRust and compile steps must have explicit bounded timeouts",
            ),
        )
        for original, replacement, expected in mutations:
            with self.subTest(original=original):
                changed = workflow[:start] + macos.replace(original, replacement, 1) + workflow[end:]
                self.assertNotEqual(changed, workflow)
                result = self._run(changed)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn(expected, result.stderr)

    def test_macos_signing_preflight_cannot_move_after_compilation(self) -> None:
        workflow = self._workflow()
        start = workflow.index("      - name: Import Code Signing Certificate\n")
        end = workflow.index("      - name: Verify Apple notarization credentials before compilation\n", start)
        block = workflow[start:end]
        changed = workflow[:start] + workflow[end:]
        insertion = changed.index("      - name: Sign Application\n")
        changed = changed[:insertion] + block + changed[insertion:]
        result = self._run(changed)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("signing and notary preflights must precede Flutter", result.stderr)

    def test_notarization_finisher_cannot_inherit_the_candidate_capture_skip(self) -> None:
        workflow = self._workflow()
        start = workflow.index("  finish-notarization:\n")
        end = workflow.index("    runs-on:", start)
        guard = workflow[start:end]
        changed_guard = guard.replace("always() && !cancelled() && ", "", 1)
        self.assertNotEqual(changed_guard, guard)
        result = self._run(workflow[:start] + changed_guard + workflow[end:])
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("even when candidate capture was skipped", result.stderr)

    def test_readonly_framework_signing_preparation_is_required(self) -> None:
        signer_path = ROOT / 'scripts/apple/sign_release_app.sh'
        original = Path.read_text
        signer = original(signer_path)
        command = 'python3 scripts/apple/prepare_macos_app_for_signing.py "$APP_PATH"'
        self.assertIn(command, signer)
        invalid = signer.replace(command, 'echo skipped preparation', 1)
        def read(path, *args, **kwargs):
            return invalid if path == signer_path else original(path, *args, **kwargs)
        errors = io.StringIO()
        with patch.object(Path, 'read_text', read), patch.object(sys, 'argv', [str(CHECKER)]):
            with redirect_stderr(errors), self.assertRaises(SystemExit) as result:
                runpy.run_path(str(CHECKER), run_name='__main__')
        self.assertEqual(result.exception.code, 1)
        self.assertIn('prepare read-only embedded copies', errors.getvalue())

    def test_release_sparse_checkout_cannot_omit_coverage_validator(self) -> None:
        workflow = self._workflow()
        entry = '            scripts/**\n'
        self.assertIn(entry, workflow)
        start = workflow.index("  create-release:\n")
        prefix, release = workflow[:start], workflow[start:]
        result = self._run(prefix + release.replace(entry, '', 1))
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('sparse checkout must include every executed script', result.stderr)

    def test_successful_compilation_must_be_retained_before_signing(self) -> None:
        workflow = self._workflow()
        command = 'run: python3 "$GITHUB_WORKSPACE/scripts/retain_macos_app.py" capture'
        self.assertIn(command, workflow)
        result = self._run(workflow.replace(command, 'run: echo missing snapshot', 1))
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('snapshots must survive packaging failure', result.stderr)

    def test_macos_signing_preflight_requires_public_chain_and_real_probe(self) -> None:
        for removed in (
            '          security import "$CHAIN_PATH" -k "$KEYCHAIN_PATH"\n',
            '          codesign --verify --strict "$RUNNER_TEMP/macos-signing-probe"\n',
        ):
            with self.subTest(removed=removed):
                workflow = self._workflow()
                self.assertIn(removed, workflow)
                result = self._run(workflow.replace(removed, "", 1))
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("preflight must qualify its isolated keychain", result.stderr)

    def test_github_only_macos_release_skips_optional_developer_id_signing(self) -> None:
        workflow = self._workflow().replace(
            'if [[ "$REQUIRE_HOMEBREW_CASK" != "true" ]]; then',
            "if false; then",
            1,
        )
        self.assertNotEqual(workflow, self._workflow(), "signing mutation must match")

        result = self._run(workflow)

        self.assertNotEqual(result.returncode, 0)
        self.assertIn(
            "GitHub-only macOS releases must ignore optional Developer ID secrets",
            result.stderr,
        )

    def test_windows_release_requires_pinned_torrent_dependencies(self) -> None:
        workflow = self._workflow()
        step = (
            "      - name: Download and verify pinned Windows torrent dependencies\n"
            "        shell: pwsh\n"
            "        run: .\\windows\\tool\\download-pinned-torrent-dependencies.ps1\n\n"
        )
        self.assertIn(step, workflow, "torrent dependency step changed")
        workflow = workflow.replace(step, "", 1)

        result = self._run(workflow)

        self.assertNotEqual(result.returncode, 0)
        self.assertIn(
            "Windows release builds must predownload and verify Boost/libtorrent",
            result.stderr,
        )

    def test_windows_cmake_install_prefix_stays_concrete_and_bundles_use_target_dir(self) -> None:
        cmake = self._cmake()
        mutations = (
            (
                'set(CMAKE_INSTALL_PREFIX "${CMAKE_BINARY_DIR}" CACHE PATH',
                'set(CMAKE_INSTALL_PREFIX "${BUILD_BUNDLE_DIR}" CACHE PATH',
            ),
            (
                'set(INSTALL_BUNDLE_LIB_DIR "${BUILD_BUNDLE_DIR}")',
                'set(INSTALL_BUNDLE_LIB_DIR "${CMAKE_INSTALL_PREFIX}")',
            ),
            (
                'set(CMAKE_INSTALL_SYSTEM_RUNTIME_DESTINATION "${BUILD_BUNDLE_DIR}")',
                'set(CMAKE_INSTALL_SYSTEM_RUNTIME_DESTINATION ".")',
            ),
        )
        for original, mutated in mutations:
            with self.subTest(original=original):
                self.assertIn(original, cmake, f"missing Windows install setting: {original}")
                result = self._run(self._workflow(), cmake=cmake.replace(original, mutated, 1))

                self.assertNotEqual(result.returncode, 0)
                self.assertIn(
                    "Windows must keep CMAKE_INSTALL_PREFIX concrete and route app bundle files",
                    result.stderr,
                )

    def test_windows_release_build_requires_native_jdk_for_jni(self) -> None:
        prefix, windows = self._workflow().split("  build-windows:\n", 1)
        java_step = (
            '      - name: Setup Java\n'
            '        uses: actions/setup-java@d1374f8ac74474200d16ef8ecee22c7ae7a51880 # v6.3.0\n'
            '        with:\n'
            '          distribution: microsoft\n'
            '          java-version: "21"\n'
            '          verify-signature: true\n'
            '          force-download: true\n'
            "          architecture: ${{ matrix.arch == 'arm64' && 'aarch64' || 'x64' }}\n"
        )
        self.assertIn(java_step, windows)
        workflow = prefix + "  build-windows:\n" + windows.replace(java_step, "", 1)

        result = self._run(workflow)

        self.assertNotEqual(result.returncode, 0)
        self.assertIn(
            "Windows release builds must provision signature-verified native JDK 21 for JNI",
            result.stderr,
        )

    def test_java_workflows_require_verified_microsoft_jdk_downloads(self) -> None:
        baseline = self._run(self._workflow())
        self.assertEqual(baseline.returncode, 0, baseline.stderr)

        mutations = (
            (
                '          distribution: microsoft\n',
                '          distribution: temurin\n',
                "actions/setup-java must use Microsoft OpenJDK",
            ),
            (
                '          verify-signature: true\n',
                '          verify-signature: false\n',
                "setup-java must download and enforce JDK package signatures",
            ),
            (
                '          force-download: true\n',
                '          force-download: false\n',
                "setup-java must download and enforce JDK package signatures",
            ),
        )
        for original, replacement, expected in mutations:
            with self.subTest(expected=expected):
                workflow = self._workflow()
                self.assertIn(original, workflow, "JDK setup fixture changed")
                result = self._run(workflow.replace(original, replacement, 1))

                self.assertNotEqual(result.returncode, 0)
                self.assertIn(expected, result.stderr)

    def test_sdk_manifest_loader_cannot_be_removed(self) -> None:
        workflow = self._workflow().replace(
            'run: python3 scripts/flutter/load_sdk_pin.py --github-env',
            'run: echo skipped', 1)
        result = self._run(workflow)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('single immutable SDK manifest', result.stderr)

    def test_windows_arm_flutter_without_release_tag_is_rejected(self) -> None:
        action = self._action().replace(
            'git -C $root fetch --depth 1 origin "refs/tags/${version}:refs/tags/${version}"',
            "git -C $root fetch --depth 1 origin 6655482ec06e547f90abf8ae7590466f4415978d",
            1,
        )
        self.assertNotEqual(action, self._action(), "fixture mutation no longer matches the action")

        result = self._run(self._workflow(), action)

        self.assertNotEqual(result.returncode, 0)
        self.assertIn("refs/tags/${version}", result.stderr)

    def test_mutable_download_in_signing_step_is_rejected(self) -> None:
        workflow = self._mutate_signer(
            "          try {\n",
            "          Invoke-WebRequest -Uri https://raw.githubusercontent.com/example/main/sign.dart -OutFile sign.dart\n"
            "          try {\n",
        )

        result = self._run(workflow)

        self.assertNotEqual(result.returncode, 0)
        self.assertIn("mutable or ad-hoc input: raw.githubusercontent.com", result.stderr)
        self.assertIn("mutable or ad-hoc input: invoke-webrequest", result.stderr)

    def test_inline_dependency_resolution_in_signing_step_is_rejected(self) -> None:
        workflow = self._mutate_signer(
            "          try {\n",
            "          Set-Content -Path pubspec.yaml -Value 'dependencies: {}'\n"
            "          dart pub get\n"
            "          try {\n",
        )

        result = self._run(workflow)

        self.assertNotEqual(result.returncode, 0)
        self.assertIn("mutable or ad-hoc input: pubspec.yaml", result.stderr)
        self.assertIn("mutable or ad-hoc input: dart pub get", result.stderr)

    def test_downloaded_signer_execution_is_rejected(self) -> None:
        workflow = self._workflow().replace(
            "dart run auto_updater:sign_update pleazyng-windows-installer.exe $keyPath",
            "dart run sign.dart pleazyng-windows-installer.exe $keyPath",
            1,
        )

        result = self._run(workflow)

        self.assertNotEqual(result.returncode, 0)
        self.assertIn("must execute the locked auto_updater package", result.stderr)

    def test_unlocked_install_is_rejected(self) -> None:
        prefix, package_and_after = self._workflow().split("  package-windows:\n", 1)
        workflow = prefix + "  package-windows:\n" + package_and_after.replace(
            "flutter pub get --enforce-lockfile --no-example",
            "flutter pub get",
            1,
        )

        result = self._run(workflow)

        self.assertNotEqual(result.returncode, 0)
        self.assertIn("enforced root dependency lock", result.stderr)

    def test_missing_finally_cleanup_is_rejected(self) -> None:
        workflow = self._mutate_signer("          } finally {\n", "          }\n")

        result = self._run(workflow)

        self.assertNotEqual(result.returncode, 0)
        self.assertIn("cleanup must run from a finally block", result.stderr)

    def test_libmpv_cache_without_lock_identity_is_rejected(self) -> None:
        workflow = self._workflow().replace(
            "hashFiles('mpv-build.lock.json', 'scripts/fetch_linux_libmpv.py')",
            "hashFiles('linux/packaging/native-inputs.json')",
            1,
        )

        result = self._run(workflow)

        self.assertNotEqual(result.returncode, 0)
        self.assertIn("mpv-build lock", result.stderr)

    def test_linux_apt_cache_prepares_fluid_synth_alternative_path_before_restore(self) -> None:
        workflow = yaml.safe_load(self._workflow())
        steps = workflow['jobs']['linux-bundle']['steps']
        prepare = next(step for step in steps if step.get('name') == 'Prepare FluidSynth alternative directory')
        cache = next(step for step in steps if step.get('name') == 'Cache APT packages')
        self.assertLess(steps.index(prepare), steps.index(cache))
        self.assertEqual(prepare['run'], 'sudo mkdir -p /usr/share/sounds/sf3')
        self.assertEqual(cache['with']['version'], 'trusted-build-v1.3')

    def test_workflow_apt_updates_skip_mirror_translation_indexes(self) -> None:
        for line in self._workflow().splitlines():
            if 'apt-get update' in line:
                with self.subTest(line=line.strip()):
                    self.assertIn('Acquire::Languages=none', line)
                    self.assertIn('Acquire::By-Hash=force', line)

    def test_windows_mpv_download_must_allow_the_locked_fork(self) -> None:
        downloader = WINDOWS_MPV_DOWNLOADER.read_text(encoding="utf-8").replace(
            "snapetech-org/mpv-build",
            "edde746/mpv-build",
            1,
        )
        self.assertNotEqual(downloader, WINDOWS_MPV_DOWNLOADER.read_text(encoding="utf-8"))

        result = self._run(self._workflow(), mpv_downloader=downloader)

        self.assertNotEqual(result.returncode, 0)
        self.assertIn(
            "Windows MPV downloader must validate the locked snapetech-org/mpv-build artifact base",
            result.stderr,
        )

    def test_windows_mpv_download_must_reject_nonstandard_https_ports(self) -> None:
        downloader = WINDOWS_MPV_DOWNLOADER.read_text(encoding="utf-8").replace(
            "    $base.Port -ne 443 -or\n",
            "",
            1,
        )
        self.assertNotEqual(downloader, WINDOWS_MPV_DOWNLOADER.read_text(encoding="utf-8"))

        result = self._run(self._workflow(), mpv_downloader=downloader)

        self.assertNotEqual(result.returncode, 0)
        self.assertIn(
            "Windows MPV downloader must validate the locked snapetech-org/mpv-build artifact base",
            result.stderr,
        )

    def test_windows_native_cache_without_lock_identity_is_rejected(self) -> None:
        cache_identity = (
            "hashFiles('windows/CMakeLists.txt', 'mpv-build.lock.json', "
            "'windows/tool/build-toolchain.lock.json')"
        )
        workflow = self._workflow().replace(
            cache_identity,
            "hashFiles('windows/CMakeLists.txt')",
            1,
        )

        result = self._run(workflow)

        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Windows native cache identity", result.stderr)

    def test_windows_cmake_with_literal_checksum_is_rejected(self) -> None:
        cmake = self._cmake().replace(
            'string(JSON MPV_SHA256 GET "${MPV_LOCK}" artifacts windows assets "${MPV_ARCH}" checksum)',
            'set(MPV_SHA256 "94c0e4d27794fb3bb754b0c62409c6b0cf17161fbafa16c3213d0239821a6836")',
            1,
        )
        self.assertNotEqual(cmake, self._cmake())

        result = self._run(self._workflow(), cmake=cmake)

        self.assertNotEqual(result.returncode, 0)
        self.assertIn("not a literal", result.stderr)

    def test_windows_cmake_without_fel_receipt_is_rejected(self) -> None:
        cmake = self._cmake().replace(
            'string(JSON FEL_ENGINE_ID GET "${MPV_LOCK}" nativePackages windows "${MPV_ARCH}" capabilities felEngineId)\n',
            "",
            1,
        )
        self.assertNotEqual(cmake, self._cmake())

        result = self._run(self._workflow(), cmake=cmake)

        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Windows CMake must require a FEL identity receipt", result.stderr)

    def test_windows_downloader_without_fel_receipt_is_rejected(self) -> None:
        downloader = WINDOWS_MPV_DOWNLOADER.read_text(encoding="utf-8").replace(
            "felEngineId",
            "engineIdentity",
        )
        self.assertNotEqual(downloader, WINDOWS_MPV_DOWNLOADER.read_text(encoding="utf-8"))

        result = self._run(self._workflow(), mpv_downloader=downloader)

        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Windows MPV downloader must require the matching FEL identity receipt", result.stderr)

    def test_linux_fetch_without_shared_script_is_rejected(self) -> None:
        workflow = self._workflow().replace(
            "python3 scripts/fetch_linux_libmpv.py --dest libmpv-prefix",
            "tar --zstd -xf libmpv.tar.zst -C libmpv-prefix",
            1,
        )

        result = self._run(workflow)

        self.assertNotEqual(result.returncode, 0)
        self.assertIn("fetch_linux_libmpv.py", result.stderr)

    def test_linux_bundle_without_the_pinned_vulkan_loader_is_rejected(self) -> None:
        workflow = self._workflow().replace(
            '          cp -a libmpv-prefix/lib/libvulkan.so* "$BUNDLE_LIB/"\n',
            '',
            1,
        )
        self.assertNotEqual(workflow, self._workflow())
        result = self._run(workflow)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("pinned Vulkan loader", result.stderr)

    def test_draft_release_with_tag_mismatched_to_pubspec_is_rejected(self) -> None:
        workflow = self._workflow().replace(
            'if [[ "$ACTION" == "release" && "$RELEASE_TAG" != "v$PACKAGE_VERSION" ]]; then',
            'if false; then',
            1,
        )
        self.assertNotEqual(workflow, self._workflow(), "fixture mutation no longer matches workflow")

        result = self._run(workflow)

        self.assertNotEqual(result.returncode, 0)
        self.assertIn("release mode must validate the requested version", result.stderr)

    def test_release_tag_must_be_an_ancestor_with_only_allowlisted_changes(self) -> None:
        workflow = self._workflow().replace(
            'if ! git merge-base --is-ancestor "$release_commit" "$GITHUB_SHA"; then',
            "if false; then",
            1,
        )
        self.assertNotEqual(workflow, self._workflow(), "fixture mutation no longer matches workflow")

        result = self._run(workflow)

        self.assertNotEqual(result.returncode, 0)
        self.assertIn("release tags must be immutable ancestors of trusted main", result.stderr)

    def test_release_tag_changed_path_allowlist_is_required(self) -> None:
        self.assertIn(
            "scripts/prepare_apple_jit_scratch.sh",
            self._workflow(),
            "Apple workspace staging must be allowed by the workflow's frozen-tag guard",
        )
        workflow = self._workflow().replace(
            "tools/webos/compatibility.json|",
            "",
            1,
        )
        self.assertNotEqual(workflow, self._workflow(), "fixture mutation no longer matches workflow")

        result = self._run(workflow)

        self.assertNotEqual(result.returncode, 0)
        self.assertIn("release tags must be immutable ancestors of trusted main", result.stderr)

    def test_release_run_without_tagged_name_is_rejected(self) -> None:
        workflow = self._workflow().replace(
            next(line for line in self._workflow().splitlines(keepends=True) if line.startswith("run-name:")),
            "",
            1,
        )
        self.assertNotEqual(workflow, self._workflow(), "fixture mutation no longer matches workflow")

        result = self._run(workflow)

        self.assertNotEqual(result.returncode, 0)
        self.assertIn(
            "build and release run names must uniquely identify tvOS runner recovery attempts",
            result.stderr,
        )

    def test_automatic_release_triggers_are_rejected(self) -> None:
        workflow = self._workflow().replace(
            "on:\n  workflow_dispatch:\n",
            "on:\n  push:\n    tags: ['v*']\n  workflow_dispatch:\n",
            1,
        )
        self.assertNotEqual(workflow, self._workflow(), "fixture mutation no longer matches workflow")

        result = self._run(workflow)

        self.assertNotEqual(result.returncode, 0)
        self.assertIn("must be manually dispatched", result.stderr)

    def test_build_only_mode_cannot_create_a_draft_release(self) -> None:
        workflow = self._workflow().replace("needs.validate-trusted-ref.outputs.action == 'release' && ", "", 1)
        self.assertNotEqual(workflow, self._workflow(), "fixture mutation no longer matches release guard")
        result = self._run(workflow)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("draft release creation must require a successful complete build", result.stderr)

    def test_public_qa_build_gate_is_owner_scoped_and_cannot_publish(self) -> None:
        workflow = self._workflow()
        request = workflow.split("      - name: Resolve release request\n", 1)[1].split(
            "      - name: Verify hosted tvOS runner-acquisition retry source\n", 1
        )[0]
        for required in (
            '"$EVENT_NAME" == "workflow_dispatch"',
            '"$ACTOR" == "snapetech"',
            '"$REF_NAME" == qa/*',
            '"$ACTION" == "build"',
            '"$MODE" == "release"',
            '"$RUNNER_POOL" == "public"',
            '"$INCLUDE_WEBOS_BUILD" == "false"',
            '"$INCLUDE_APPLE_STORE_BUILD" == "false"',
            '"$PREPARE_HOMEBREW_CASK" == "false"',
            'qa_build_allowed=$QA_BUILD_ALLOWED',
        ):
            with self.subTest(required=required):
                self.assertIn(required, request)
        self.assertLess(
            request.index("QA_BUILD_ALLOWED=false"),
            request.index('"$QA_BUILD_ALLOWED" != "true"'),
        )
        self.assertIn(
            '"$GITHUB_REF" != "refs/heads/main" && "$QA_BUILD_ALLOWED" != "true"',
            workflow,
        )
        self.assertIn("appstore_candidate: false", workflow)
        self.assertIn(
            "PLEZYNG_ALLOW_QA_SNAP: ${{ needs.validate-trusted-ref.outputs.qa_build_allowed }}",
            workflow,
        )
        self.assertIn("inputs.action == 'release'", workflow.split("  create-release:\n", 1)[1])

        validation = next(
            step for step in yaml.safe_load(workflow)["jobs"]["validate-trusted-ref"]["steps"]
            if step.get("name") == "Validate action and runner pool"
        )
        command = validation["run"].replace(
            "${{ steps.request.outputs.include_webos_release }}", "true"
        ).replace("${{ steps.request.outputs.include_webos_build }}", "false")
        for action, expected_success in (("build", True), ("release", False)):
            with self.subTest(webos_action=action):
                result = subprocess.run(
                    ["bash", "-e", "-u", "-o", "pipefail", "-c", command],
                    env={**os.environ, "ACTION": action, "RUNNER_POOL": "public", "MODE": "release"},
                    text=True, capture_output=True,
                )
                self.assertEqual(result.returncode == 0, expected_success, result.stdout + result.stderr)
                if not expected_success:
                    self.assertIn("A public webOS release requires building the webOS candidate.", result.stderr)

        mutations = (
            workflow.replace('"$ACTOR" == "snapetech"', '"$ACTOR" != ""'),
            workflow.replace('"$RUNNER_POOL" == "public"', '"$RUNNER_POOL" != "private"'),
            workflow.replace('"$ACTION" == "build"', '"$ACTION" == "release"'),
            workflow.replace('"$INCLUDE_WEBOS_BUILD" == "false"', '"$INCLUDE_WEBOS_BUILD" == "true"'),
        )
        for changed in mutations:
            with self.subTest(changed=changed[:80]):
                self.assertNotEqual(changed, workflow)
                result = self._run(changed)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("owner-only QA build paths", result.stderr)

    def test_qa_branch_private_webos_validation_is_owner_scoped(self) -> None:
        workflow = self._workflow()
        request = workflow.split("      - name: Resolve release request\n", 1)[1].split(
            "      - name: Verify hosted tvOS runner-acquisition retry source\\n", 1
        )[0]
        for required in (
            '"$EVENT_NAME" == "workflow_dispatch"',
            '"$ACTOR" == "snapetech"',
            '"$REF_NAME" == qa/*',
            '"$ACTION" == "build"',
            '"$MODE" == "webos-validation" && "$RUNNER_POOL" == "hybrid"',
            '"$INCLUDE_WEBOS_BUILD_INPUT" == "true"',
            '"$INCLUDE_APPLE_STORE_BUILD" == "false"',
            '"$PREPARE_HOMEBREW_CASK" == "false"',
            '"$PRIVATE_APPLE_SIGNING_UNAVAILABLE" == "false"',
            '-z "$APPLE_STORE_IDENTITY_INPUT"',
            '"$APPLE_STORE_CONFLICTING_INPUTS" == "false"',
            '-z "$CANDIDATE_REF$REUSE_PLATFORMS$REUSE_ANDROID$REUSE_WEBOS$MACOS_COMPILATION_JOB$MACOS_PACKAGE_RUN"',
            '-z "$RECOVERY_SOURCE_SHA$RECOVERY_PRODUCT_SHA$REUSE_REPAIRED_RUN$RUNNER_ACQUISITION_RETRY_OF"',
        ):
            with self.subTest(required=required):
                self.assertIn(required, request)
        guard_start = request.index("          QA_BUILD_ALLOWED=false")
        guard_end = request.index('\n          if [[ ( "$REF_TYPE" != "branch"', guard_start)
        guard = request[guard_start:guard_end]
        base_env = {
            "EVENT_NAME": "workflow_dispatch",
            "ACTOR": "snapetech",
            "REF_TYPE": "branch",
            "REF_NAME": "qa/headless-build-qualification-20261218",
            "ACTION": "build",
            "MODE": "webos-validation",
            "RUNNER_POOL": "hybrid",
            "INCLUDE_WEBOS_BUILD_INPUT": "true",
            "INCLUDE_APPLE_STORE_BUILD": "false",
            "PREPARE_HOMEBREW_CASK": "false",
            "PRIVATE_APPLE_SIGNING_UNAVAILABLE": "false",
            "APPLE_STORE_IDENTITY_INPUT": "",
            "APPLE_STORE_CONFLICTING_INPUTS": "false",
            "CANDIDATE_REF": "",
            "REUSE_PLATFORMS": "",
            "REUSE_ANDROID": "",
            "REUSE_WEBOS": "",
            "MACOS_COMPILATION_JOB": "",
            "MACOS_PACKAGE_RUN": "",
            "RECOVERY_SOURCE_SHA": "",
            "RECOVERY_PRODUCT_SHA": "",
            "REUSE_REPAIRED_RUN": "",
            "RUNNER_ACQUISITION_RETRY_OF": "",
            "REBUILD_MACOS": "false",
            "REBUILD_IOS": "false",
            "REBUILD_TVOS": "false",
            "REBUILD_LINUX": "false",
        }

        def allowed(overrides: dict[str, str] | None = None) -> bool:
            result = subprocess.run(
                ["bash", "-e", "-u", "-o", "pipefail", "-c",
                 guard + '\nprintf "qa_build_allowed=%s\\n" "$QA_BUILD_ALLOWED"'],
                env={**os.environ, **base_env, **(overrides or {})},
                text=True, capture_output=True,
            )
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            return "qa_build_allowed=true" in result.stdout

        self.assertTrue(allowed())
        for override in (
            {"ACTOR": "other-writer"},
            {"EVENT_NAME": "push"},
            {"REF_NAME": "main"},
            {"RUNNER_POOL": "public"},
            {"RUNNER_POOL": "private"},
            {"MODE": "release"},
            {"INCLUDE_WEBOS_BUILD_INPUT": "false"},
            {"INCLUDE_APPLE_STORE_BUILD": "true"},
            {"PRIVATE_APPLE_SIGNING_UNAVAILABLE": "true"},
            {"CANDIDATE_REF": "v3.0.64"},
            {"RECOVERY_SOURCE_SHA": "0123456789abcdef"},
            {"RUNNER_ACQUISITION_RETRY_OF": "12345"},
        ):
            with self.subTest(override=override):
                self.assertFalse(allowed(override))
        self.assertIn("needs.select-runners.outputs.webos == 'private'", workflow)

    def test_tizen_qa_tester_package_is_owner_scoped_and_nonpublishing(self) -> None:
        tizen = yaml.safe_load((ROOT / ".github/workflows/tizen.yml").read_text())
        condition = tizen["jobs"]["package"]["if"]

        for required in (
            "github.event_name == 'workflow_dispatch'",
            "github.actor == 'snapetech'",
            "startsWith(github.ref, 'refs/heads/qa/')",
            "inputs.runner_pool == 'private'",
            "inputs.action == 'tizen'",
            "inputs.build_package",
            "inputs.tester_build",
            "!inputs.store_build",
            "!inputs.include_seller_office_handoff",
            "inputs.security_profile == ''",
        ):
            with self.subTest(required=required):
                self.assertIn(required, condition)

    def test_webos_candidate_build_is_independent_of_public_release_opt_in(self) -> None:
        workflow = self._workflow()
        start = workflow.index("  build-webos:\n")
        end = workflow.index("  build-tizen:\n", start)
        webos_job = workflow[start:end].replace(
            "outputs.include_webos_build == 'true'",
            "outputs.include_webos_release == 'true'",
            1,
        )
        workflow = workflow[:start] + webos_job + workflow[end:]

        result = self._run(workflow)

        self.assertNotEqual(result.returncode, 0)
        self.assertIn("versioned builds must build webOS independently", result.stderr)

    def test_webos_release_cannot_skip_package_source_verification(self) -> None:
        workflow = self._workflow().replace(
            'python3 tools/webos/check_release_package.py',
            'echo missing package verification', 1,
        )
        self.assertNotEqual(workflow, self._workflow())
        result = self._run(workflow)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('verify the built webOS package', result.stderr)

    def test_tizen_cannot_assume_host_rustup_or_skip_early_validation(self):
        path = ROOT / '.github/workflows/tizen.yml'
        original = Path.read_text
        workflow = original(path)
        for before, after in [
            ('if ! command -v rustup >/dev/null; then packages+=(rustup); fi', 'true'),
            ('          rustup --version', '          true'),
            ('      - name: Install Tizen host build prerequisites\n',
             '      - name: Install Tizen host build prerequisites\n        if: false\n'),
        ]:
            with self.subTest(before=before):
                invalid = workflow.replace(before, after, 1)
                self.assertNotEqual(invalid, workflow)
                def read(candidate, *args, **kwargs):
                    return invalid if candidate == path else original(candidate, *args, **kwargs)
                errors = io.StringIO()
                with patch.object(Path, 'read_text', read), patch.object(sys, 'argv', [str(CHECKER)]), \
                        redirect_stderr(errors), self.assertRaises(SystemExit) as result:
                    runpy.run_path(str(CHECKER), run_name='__main__')
                self.assertEqual(result.exception.code, 1)
                self.assertIn('provision and verify rustup', errors.getvalue())

    def test_versioned_tizen_build_stays_arm_and_store_gated(self) -> None:
        workflow = self._workflow().replace(
            "      architecture: arm\n", "      architecture: x64\n", 1
        )
        self.assertNotEqual(workflow, self._workflow(), "fixture mutation no longer matches Tizen call")

        result = self._run(workflow)

        self.assertNotEqual(result.returncode, 0)
        self.assertIn("ARM Tizen tester workflow without store handoff", result.stderr)

    def test_webos_private_retention_requires_mounted_storage_preflight(self) -> None:
        workflow = self._workflow().replace(
            "python3 tools/webos/retain_private_candidate.py --preflight",
            "echo missing private output check",
            1,
        )
        self.assertNotEqual(workflow, self._workflow())
        result = self._run(workflow)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("webOS candidates must survive guest cleanup", result.stderr)

    def test_release_must_attach_the_verified_tizen_tester_handoff(self) -> None:
        workflow = self._workflow().replace(
            "            echo artifacts/tizen/pleazyng-tizen-arm-tester-handoff.zip\n",
            "",
            1,
        )
        self.assertNotEqual(workflow, self._workflow(), "fixture mutation no longer matches Tizen release asset")

        result = self._run(workflow)

        self.assertNotEqual(result.returncode, 0)
        self.assertIn("verified ARM Tizen tester handoff must be attached", result.stderr)

    def test_release_creation_cannot_request_historical_workflow_target(self) -> None:
        workflow = self._workflow().replace(
            "          target_commitish: main\n",
            "          target_commitish: ${{ needs.validate-trusted-ref.outputs.release_commit }}\n",
            1,
        )
        self.assertNotEqual(workflow, self._workflow(), "fixture mutation no longer matches workflow")

        result = self._run(workflow)

        self.assertNotEqual(result.returncode, 0)
        self.assertIn("default branch permission target", result.stderr)

    def test_release_tag_preflight_binds_annotated_and_lightweight_tags(self) -> None:
        workflow = yaml.safe_load(self._workflow())
        body = next(s['run'] for s in workflow['jobs']['create-release']['steps']
                    if s.get('name') == 'Verify existing immutable release tag')
        script = body.split("python3 - <<'PY'\n", 1)[1].rsplit('\nPY', 1)[0]
        expected = 'a' * 40
        cases = [
            ([{'object': {'type': 'commit', 'sha': expected}}], True),
            ([{'object': {'type': 'tag', 'sha': 'b' * 40}},
              {'object': {'type': 'commit', 'sha': expected}}], True),
            ([{'object': {'type': 'commit', 'sha': 'c' * 40}}], False),
        ]
        for responses, succeeds in cases:
            with self.subTest(responses=responses), patch.dict(os.environ, {
                    'GITHUB_REPOSITORY': 'snapetech-org/pleazyng', 'RELEASE_TAG': 'v3.0.3',
                    'EXPECTED_RELEASE_COMMIT': expected}), patch.object(
                        subprocess, 'check_output', side_effect=[json.dumps(r) for r in responses]) as api:
                if succeeds:
                    with patch('builtins.print'):
                        exec(compile(script, 'release-tag-preflight', 'exec'), {})
                else:
                    with self.assertRaisesRegex(ValueError, 'Immutable release tag changed'):
                        exec(compile(script, 'release-tag-preflight', 'exec'), {})
                self.assertEqual(api.call_args_list[0].args[0][-1],
                                 'repos/snapetech-org/pleazyng/git/ref/tags/v3.0.3')
                self.assertEqual(api.call_count, len(responses))

    def test_release_tag_preflight_must_compare_the_validated_source(self) -> None:
        workflow = self._workflow().replace("if obj['sha'] != expected:", "if False:", 1)
        self.assertNotEqual(workflow, self._workflow())
        result = self._run(workflow)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('must remain bound to the validated immutable tag commit', result.stderr)



if __name__ == "__main__":
    unittest.main()
