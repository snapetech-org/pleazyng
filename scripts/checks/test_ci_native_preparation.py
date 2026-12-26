#!/usr/bin/env python3
"""Guard the prerequisite order that caused exact-head native CI failures."""
from pathlib import Path
import os
import re
import shlex
import subprocess
import unittest

import yaml


ROOT = Path(__file__).resolve().parents[2]
WORKFLOW = ROOT / '.github/workflows/ci.yml'
APPLE_SUITE = ROOT / '.github/actions/apple-native-reliability/action.yml'


def job(text: str, name: str) -> str:
    match = re.search(rf'^  {re.escape(name)}:\n(.*?)(?=^  [\w-]+:|\Z)', text, re.M | re.S)
    if match is None:
        raise AssertionError(f'Missing CI job: {name}')
    return match.group(1)


def step(text: str, name: str) -> str:
    match = re.search(rf'^(?P<indent> +)- name: {re.escape(name)}\n.*?(?=^(?P=indent)- |\Z)', text, re.M | re.S)
    if match is None:
        raise AssertionError(f'Missing preparation step: {name}')
    return match.group(0)


class NativePreparationOrderTests(unittest.TestCase):
    def test_linux_release_moonlight_suppresses_only_assertion_counter_warning(self):
        cmake = (ROOT / 'native/games/moonlight/CMakeLists.txt').read_text()
        self.assertIn(
            'if(CMAKE_SYSTEM_NAME STREQUAL "Linux" AND\n'
            '   CMAKE_C_COMPILER_ID STREQUAL "Clang" AND\n'
            '   CMAKE_C_COMPILER_VERSION VERSION_GREATER_EQUAL "23")',
            cmake,
        )
        self.assertIn(
            'target_compile_options(moonlight-common-c PRIVATE\n'
            '    "$<$<NOT:$<CONFIG:Debug>>:-Wno-unused-but-set-global>")',
            cmake,
        )

    def test_independent_ci_jobs_can_start_without_waiting_for_other_suites(self):
        workflow = WORKFLOW.read_text()
        jobs = yaml.safe_load(workflow)['jobs']
        for name in ('android-test', 'linux-native-test', 'server'):
            with self.subTest(job=name):
                # December's capacity selector must finish before a runner is
                # chosen. This is not a dependency on another test suite: the
                # three jobs remain parallel after that small read-only check.
                needs = jobs[name].get('needs', [])
                if isinstance(needs, str):
                    needs = [needs]
                self.assertEqual(needs, ['select-runners'])
                self.assertIn('needs.select-runners.outputs.', jobs[name]['runs-on'])
                self.assertIn('Require available runner capacity', job(workflow, name))
        selector = jobs['select-runners']
        self.assertNotIn('needs', selector)
        self.assertEqual(selector['runs-on'], 'ubuntu-24.04')

    def test_linux_registered_native_tests_are_built_before_ctest(self):
        cmake = (ROOT / 'linux/runner/CMakeLists.txt').read_text()
        registered = re.findall(r'add_test\(NAME (\w+) COMMAND \1\)', cmake)
        self.assertTrue(registered)
        body = job(WORKFLOW.read_text(), 'linux-native-test')
        build = step(body, 'Build Linux native reliability tests')
        for executable in registered:
            with self.subTest(executable=executable):
                self.assertRegex(build, rf'(?m)^\s+{re.escape(executable)}(?:\s+\\)?\s*$')
        self.assertLess(body.index(build), body.index('Run Linux native reliability tests'))
        dependencies = step(body, 'Install Linux native test dependencies')
        self.assertIn('libdrm-dev', dependencies)
        self.assertIn('libwayland-dev', dependencies)

    def test_thread_sanitizer_uses_hosted_runner_and_qualifies_process_local_aslr(self):
        workflow = WORKFLOW.read_text()
        native_job = yaml.safe_load(workflow)['jobs']['linux-native-test']
        self.assertIn("matrix.sanitizer == 'thread'", native_job['runs-on'])
        self.assertIn("'ubuntu-24.04'", native_job['runs-on'])
        self.assertIn("needs.select-runners.outputs.linux_x64 == 'private'", native_job['runs-on'])

        body = job(workflow, 'linux-native-test')
        qualification = step(body, 'Qualify ThreadSanitizer with process-local ASLR')
        self.assertGreater(body.index(qualification), body.index('Install Linux native test dependencies'))
        self.assertLess(body.index(qualification), body.index('Build Linux native reliability tests'))
        self.assertIn('command -v setarch', qualification)
        self.assertIn('c++ -std=c++17', qualification)
        self.assertIn('-fsanitize=thread', qualification)
        self.assertIn('setarch "$arch" -R "$RUNNER_TEMP/tsan-runner-probe"', qualification)
        self.assertNotIn('sysctl -w', qualification)

        tests = step(body, 'Run Linux native reliability tests')
        self.assertIn('setarch "$(uname -m)" -R ctest --test-dir build/linux-native-thread', tests)
        self.assertIn('ctest --test-dir build/linux-native-address', tests)

    def test_desktop_native_builds_use_the_current_application_target(self):
        workflow = WORKFLOW.read_text()
        for platform in ('linux', 'windows'):
            with self.subTest(platform=platform):
                cmake = (ROOT / f'{platform}/CMakeLists.txt').read_text()
                binary = re.search(r'set\(BINARY_NAME "([^"]+)"\)', cmake)
                self.assertIsNotNone(binary)
                build = step(job(workflow, f'{platform}-native-test'),
                             f'Build {platform.title()} native reliability tests')
                self.assertRegex(build, rf'(?m)^\s+{re.escape(binary[1])} [\\`]\s*$')

    def test_windows_native_reliability_builds_the_registered_steam_codec_test(self):
        workflow = WORKFLOW.read_text()
        steam = (ROOT / 'native/games/steam/CMakeLists.txt').read_text()
        target = 'plezy_stream_codec_retry_test'
        self.assertIn(f'add_executable({target} ', steam)
        self.assertIn(f'add_test(NAME plezy_stream_codec_retry COMMAND {target})', steam)
        build = step(job(workflow, 'windows-native-test'),
                     'Build Windows native reliability tests')
        self.assertRegex(build, rf'(?m)^\s+{re.escape(target)} [\\`]\s*$')

    def test_linux_milkrust_jobs_provide_rustup(self):
        for workflow, lane in (('ci', 'linux-native-test'), ('ci', 'linux-packages'), ('build', 'linux-bundle')):
            body = job((WORKFLOW.parent / f'{workflow}.yml').read_text(), lane)
            launcher = step(body, 'Ensure Rust launcher for MilkRust')
            self.assertIn('if ! command -v rustup', launcher)
            self.assertIn('apt-get install -y --no-install-recommends rustup', launcher)
            self.assertLess(body.index(launcher), body.index('Build bundled MilkRust for Linux'))

    def test_android_jvm_tests_provide_rustup_for_milkrust_asset_staging(self):
        body = job(WORKFLOW.read_text(), 'android-test')
        launcher = step(body, 'Install pinned Rust launcher for Android runtime staging')
        self.assertIn('rustup_version=1.29.3', launcher)
        self.assertIn('rustup_sha256=b1c8cb14e30889e7e2999e6b69e62d9e9b9ffc0f4df8180564d306d9680e6c55', launcher)
        self.assertIn('sha256sum --check --status', launcher)
        self.assertIn('--default-toolchain none', launcher)
        self.assertIn('>> "$GITHUB_PATH"', launcher)
        self.assertNotIn('sudo', launcher)
        self.assertIn('rustup --version', launcher)
        self.assertLess(body.index(launcher), body.index('Run Android JVM unit tests'))

    def test_desktop_runtime_is_ready_before_flutter_and_cmake(self):
        text = WORKFLOW.read_text()
        for job_name, platform, architectures in (
            ('linux-native-test', 'linux', ['x64']),
            ('linux-packages', 'linux', ['x64']),
            ('windows-native-test', 'windows', ['x64', 'arm64']),
        ):
            with self.subTest(job=job_name):
                body = job(text, job_name)
                prepare = step(body, f'Build bundled MilkRust for {platform.title()}')
                # Runtime staging cannot depend on cache misses or optional flags.
                self.assertNotRegex(prepare, r'(?m)^        if:', msg=prepare)
                self.assertNotIn('continue-on-error', prepare)
                commands = re.findall(r'flutter build (?:linux|windows)\b|cmake -S (?:linux|windows)\b', body)
                self.assertTrue(commands, 'The job must configure the actual app/native targets')
                for command in commands:
                    self.assertLess(body.index(prepare), body.index(command))
                command = prepare.split('        run: ', 1)[1].strip()
                for arch in architectures:
                    args = shlex.split(command.replace('${{ matrix.arch }}', arch))
                    self.assertEqual(args[1], 'scripts/visualizer/build_runtime.py')
                    self.assertEqual(args[args.index('--platform') + 1], platform)
                    self.assertEqual(args[args.index('--architectures') + 1], arch)
                    self.assertEqual(args[args.index('--output') + 1], 'build/visualizer-native')
                if platform == 'windows':
                    self.assertIn('shell: pwsh', prepare)
                    self.assertIn('--architectures "${{ matrix.arch }}"', prepare)

    def test_apple_refresh_follows_pub_get_and_precedes_every_flutter_config(self):
        body = APPLE_SUITE.read_text()
        dependencies = step(body, 'Install locked Dart dependencies')
        self.assertIn('flutter pub get --enforce-lockfile --no-example', dependencies)
        for platform, slug in (('iOS', 'ios'), ('macOS', 'macos')):
            with self.subTest(platform=platform):
                refresh = step(body, f'Refresh pinned {platform} Swift packages')
                configure = step(body, f'Prepare {platform} Flutter build settings')
                self.assertIn(f"inputs.platform == '{platform}'", refresh)
                self.assertIn(f'run: scripts/refresh_apple_spm.sh {slug}', refresh)
                self.assertNotIn('--reset', refresh, 'Refresh must preserve the existing package cache')
                self.assertLess(body.index(dependencies), body.index(refresh))
                self.assertLess(body.index(refresh), body.index(configure))
                for match in re.finditer(rf'flutter build {slug}\b', body):
                    self.assertLess(body.index(refresh), match.start())

    def test_apple_swiftpm_refresh_receives_hosted_scratch_scope(self):
        steps = {item['name']: item for item in yaml.safe_load(APPLE_SUITE.read_text())['runs']['steps']}
        expected = '${{ steps.scratch.outputs.APPLE_HOSTED_SCRATCH }}'
        for name in ('Refresh pinned iOS Swift packages', 'Refresh pinned macOS Swift packages'):
            with self.subTest(step=name):
                self.assertEqual(steps[name]['env'].get('APPLE_HOSTED_SCRATCH'), expected)

    def test_apple_platform_suites_are_independent_and_aggregate_gate_is_required(self):
        jobs = yaml.safe_load(WORKFLOW.read_text())['jobs']
        apple = jobs['apple-native-suite']
        self.assertEqual(apple['strategy']['fail-fast'], False)
        self.assertCountEqual([row['platform'] for row in apple['strategy']['matrix']['include']],
                              ['macOS', 'tvOS'])
        self.assertEqual(apple['name'], 'Apple native reliability (${{ matrix.platform }})')
        hosted_apple_group = (
            "xcode-hosted-${{ github.run_id }}-"
            "${{ needs.select-runners.outputs.macos_arm64 == 'private' && matrix.slug || 'hosted' }}"
        )
        self.assertEqual(apple['concurrency']['group'], hosted_apple_group)
        self.assertEqual(apple['concurrency']['queue'], 'max')
        suite = next(s for s in apple['steps'] if s.get('uses') == './.github/actions/apple-native-reliability')
        self.assertEqual(suite['with']['platform'], '${{ matrix.platform }}')
        self.assertEqual(suite['timeout-minutes'], 110)
        ios = jobs['apple-native-ios-suite']
        self.assertCountEqual([row['platform'] for row in ios['strategy']['matrix']['include']], ['iOS'])
        self.assertEqual(ios['name'], 'Apple native reliability (${{ matrix.platform }})')
        self.assertEqual(ios['concurrency']['group'], hosted_apple_group)
        self.assertEqual(ios['concurrency']['queue'], 'max')
        ios_suite = next(s for s in ios['steps'] if s.get('uses') == './.github/actions/apple-native-reliability')
        self.assertEqual(ios_suite['with']['platform'], '${{ matrix.platform }}')
        self.assertIn("runner.environment == 'github-hosted'", ios_suite['with']['defer-older-iphone-smoke'])
        self.assertIn('compatibility-artifact-id', ios['outputs']['ios-compatibility-artifact-id'])
        compatibility = jobs['apple-native-ios-compatibility']
        self.assertEqual(compatibility['needs'], 'apple-native-ios-suite')
        self.assertEqual(compatibility['concurrency']['group'],
                         'xcode-hosted-${{ github.run_id }}-hosted')
        self.assertEqual(compatibility['concurrency']['queue'], 'max')
        self.assertEqual(compatibility['runs-on'], 'macos-26')
        self.assertIn('needs.apple-native-ios-suite.outputs.ios-compatibility-artifact-id', compatibility['if'])
        gate = jobs['apple-native-test']
        self.assertEqual(gate['name'], 'Apple native reliability')
        self.assertCountEqual(gate['needs'], ['apple-native-suite', 'apple-native-ios-suite', 'apple-native-ios-compatibility'])
        self.assertIn('always()', gate['if'])
        self.assertEqual(gate['steps'][0]['env']['SUITE_RESULT'], '${{ needs.apple-native-suite.result }}')
        self.assertEqual(gate['steps'][0]['env']['IOS_SUITE_RESULT'], '${{ needs.apple-native-ios-suite.result }}')
        self.assertIn('test "$IOS_COMPATIBILITY_RESULT" = success', gate['steps'][0]['run'])
        self.assertIn('test "$IOS_COMPATIBILITY_RESULT" = skipped', gate['steps'][0]['run'])
        for slug in ('macos', 'tvos', 'ios'):
            suite = ios if slug == 'ios' else apple
            self.assertIn('gha-{0}-apple-native-test-' + slug, suite['runs-on'])

    def test_motion_dispatch_uses_only_the_hosted_iphone_suite(self):
        jobs = yaml.safe_load(WORKFLOW.read_text())['jobs']
        focused = jobs['ios-motion']
        self.assertIn("github.event_name == 'workflow_dispatch'", focused['if'])
        self.assertEqual(focused['runs-on'], 'xcode-27')
        self.assertEqual(focused['strategy']['matrix']['include'], [{'platform': 'iOS', 'slug': 'ios'}])
        self.assertEqual(focused['steps'], jobs['apple-native-suite']['steps'])
        for name, config in jobs.items():
            # The selector is shared read-only capacity discovery, not a native
            # build/test lane. Every actual non-focused suite keeps its guard.
            if name not in ('ios-motion', 'select-runners'):
                self.assertIn("inputs.action != 'ios-motion'", config['if'], name)

    def test_motion_selector_names_an_existing_iphone_test(self):
        selector = re.search(r'-only-testing:RunnerTests/(\w+)/(\w+)', APPLE_SUITE.read_text())
        self.assertIsNotNone(selector)
        suite, method = selector.groups()
        source = '\n'.join(
            path.read_text()
            for path in (ROOT / 'ios/RunnerTests').glob('*.swift')
        )
        declaration = re.search(rf'^final class {suite}: XCTestCase \{{.*?^\}}', source, re.M | re.S)
        self.assertIsNotNone(declaration, suite)
        self.assertIn(f'func {method}()', declaration.group())

    def test_apple_native_job_installs_required_runtime_generators(self):
        body = job(WORKFLOW.read_text(), 'apple-native-suite')
        tools = step(body, 'Ensure CMake for the embedded Steam receiver')
        self.assertIn('command -v xcodegen >/dev/null || brew install xcodegen', tools)
        self.assertIn('command -v git-lfs >/dev/null || brew install git-lfs', tools)

    def test_private_apple_scratch_is_cleaned_when_flutter_setup_fails(self):
        steps = yaml.safe_load(WORKFLOW.read_text())['jobs']['apple-native-suite']['steps']
        setup = next(index for index, item in enumerate(steps) if item.get('name') == 'Setup Flutter')
        cleanup = next(index for index, item in enumerate(steps)
                       if item.get('name') == 'Clean Apple scratch after SDK setup failure')
        self.assertGreater(cleanup, setup)
        step_config = steps[cleanup]
        self.assertIn('always()', step_config['if'])
        self.assertIn("runner.environment == 'self-hosted'", step_config['if'])
        self.assertEqual(step_config['env']['APPLE_SCRATCH_JOB'], '${{ matrix.slug }}')
        self.assertEqual(step_config['env']['APPLE_JIT_JOB_STATUS'], '${{ job.status }}')
        self.assertIn('bash scripts/cleanup_apple_jit_scratch.sh "$APPLE_SCRATCH_JOB"', step_config['run'])

    def test_apple_suites_verify_their_selected_sdk_before_configuring_native_build_paths(self):
        prepare = yaml.safe_load(APPLE_SUITE.read_text())['runs']['steps'][0]['run']
        probes = """
            xcodebuild() { [[ "$*" == '-version' ]] && echo "Xcode $XCODE_VERSION"; }
            xcrun() { [[ "$*" == "--sdk $EXPECTED_SDK --show-sdk-version" ]] && echo "$SDK_VERSION"; }
            bash() { [[ "$1" == scripts/prepare_apple_jit_scratch.sh ]]; }
        """
        for platform, sdk, slug in [('iOS', 'iphonesimulator', 'ios'),
                                    ('macOS', 'macosx', 'macos'),
                                    ('tvOS', 'appletvsimulator', 'tvos')]:
            for runner, xcode, actual_sdk, ok in [
                ('self-hosted', '27.0', '27.0', platform != 'iOS'),
                ('self-hosted', '27.1', '27.1', platform == 'iOS'),
                ('self-hosted', '27.2', '27.0', False),
                ('self-hosted', '27.10', '27.2', platform == 'iOS'),
                ('self-hosted', 'unknown', '27.2', False),
                ('self-hosted', '26.5', '27.0', False),
                ('self-hosted', '27.0', '26.5', False),
                ('github-hosted', '26.5', '26.5', True),
            ]:
                with self.subTest(platform=platform, runner=runner, xcode=xcode, sdk=actual_sdk):
                    task_root = f"/Volumes/p/runs/p12345-1-{slug}"
                    env = dict(RUNNER_ENVIRONMENT=runner, PLATFORM=platform, XCODE_VERSION=xcode,
                               EXPECTED_SDK=sdk, SDK_VERSION=actual_sdk, GITHUB_OUTPUT='/dev/null',
                               GITHUB_RUN_ID='12345', GITHUB_RUN_ATTEMPT='1',
                               PLEZYNG_APPLE_TASK_ROOT=task_root,
                               PLEZYNG_APPLE_TASK_OWNER_FILE=(
                                   f"/Volumes/p/runs/.plezyng-apple-scratch-p12345-1-{slug}.owner"
                               ),
                               PLEZYNG_APPLE_WORKSPACE=task_root,
                               APPLE_BUILD_DIR=f'/fixture/pleazyng-12345-1-{slug}-xcode/build',
                               APPLE_SCRATCH_MODE='nfs-intermediates',
                               APPLE_SOURCE_PACKAGES_DIR=f'{task_root}/build/{slug}/SourcePackages',
                               APPLE_DERIVED_DATA_PATH=f'{task_root}/DerivedData',
                               APPLE_RESULT_BUNDLE=f'{task_root}/apple-native-reliability.xcresult',
                               RUNNER_TEMP='/fixture', PUB_CACHE=f'/fixture/apple-native-pub-{slug}')
                    result = subprocess.run(['bash', '-euo', 'pipefail', '-c', probes + prepare],
                                            env=env, capture_output=True, text=True)
                    self.assertEqual(result.returncode == 0, ok, result.stderr)

    def test_iphone_setup_checks_both_sdks_before_native_qualification(self):
        config = yaml.safe_load((ROOT / '.github/actions/setup-flutter-apple/action.yml').read_text())
        step = next(s for s in config['runs']['steps'] if s['name'] == 'Verify iPhone Duo SDK for device and simulator')
        self.assertEqual(step['if'], "inputs.require-duo-sdk == 'true'")
        probes = """
            xcrun() {
                case "$2" in
                    iphoneos) echo "$DEVICE_SDK" ;;
                    iphonesimulator) echo "$SIM_SDK" ;;
                    *) return 1 ;;
                esac
            }
        """
        for device, simulator, ok in [('27.1', '27.1', True), ('27.0', '27.1', False), ('27.1', '27.0', False)]:
            with self.subTest(device=device, simulator=simulator):
                env = dict(os.environ, RUNNER_ENVIRONMENT='github-hosted', DEVICE_SDK=device, SIM_SDK=simulator)
                result = subprocess.run(['bash', '-c', probes + step['run']], env=env, capture_output=True, text=True)
                self.assertEqual(result.returncode == 0, ok, result.stderr)

    def test_private_checkout_and_cleanup_preserve_scratch_ownership(self):
        steps = {s['name']: s for s in yaml.safe_load(APPLE_SUITE.read_text())['runs']['steps']}
        checkout = steps['Check out the exact source for this suite']['run']
        self.assertIn('if [[ "$RUNNER_ENVIRONMENT" == self-hosted ]]; then', checkout)
        self.assertIn('scripts/copy_apple_jit_sources.py "$GITHUB_WORKSPACE" "$SUITE_ROOT" "$GITHUB_SHA"', checkout)
        self.assertIn('ln -s "$APPLE_BUILD_DIR" "$SUITE_ROOT/build"', checkout)
        cleanup = steps['Clean Apple build scratch']['run']
        self.assertRegex(cleanup, r'if \[\[ "\$APPLE_HOSTED_SCRATCH" == 1 && [^\n]+\n\s+git worktree remove')
        self.assertIn('bash scripts/cleanup_apple_jit_scratch.sh "$APPLE_SCRATCH_JOB"', cleanup)

    def test_apple_simulator_evidence_is_retained_before_scratch_cleanup(self):
        action_steps = yaml.safe_load(APPLE_SUITE.read_text())['runs']['steps']
        steps = {s['name']: s for s in action_steps}
        cleanup = steps['Clean Apple build scratch']
        for name, condition, artifact, output in (
            ('Retain failed Apple native test results', 'failure()', 'apple-native-results',
             'steps.scratch.outputs.APPLE_RESULT_BUNDLE'),
            ('Retain Apple simulator ownership receipt', 'always()', 'apple-simulator',
             'steps.destination.outputs.APPLE_SIMULATOR_RECEIPT'),
        ):
            with self.subTest(name=name):
                upload = steps[name]
                self.assertIn(condition, upload['if'])
                self.assertTrue(upload['uses'].startswith('actions/upload-artifact@'))
                self.assertEqual(upload['with']['name'],
                                 artifact + '-${{ inputs.platform }}-${{ github.run_id }}-${{ github.run_attempt }}')
                self.assertIn('${{ ' + output + ' }}', upload['with']['path'].splitlines())
                self.assertLess(action_steps.index(upload), action_steps.index(cleanup))

    def test_flutter_shards_cover_each_test_once_with_deterministic_assignment(self):
        from scripts.ci.flutter_test_shard import partition
        files = ['test/slow_test.dart', 'test/other_test.dart', 'test/new_test.dart', 'test/fast_test.dart']
        groups = partition(files, {files[0]: 100}, 3)
        self.assertEqual([files[0]], groups[0])
        self.assertEqual(sorted(files), sorted(p for group in groups for p in group))
        self.assertEqual(groups, partition(list(reversed(files)), {files[0]: 100}, 3))

    def test_unit_job_is_the_only_full_application_suite(self):
        workflow = WORKFLOW.read_text()
        analysis = job(workflow, 'analyze')
        unit = job(workflow, 'test-extras') + job(workflow, 'reader-browser')
        shards = job(workflow, 'test-shards')
        self.assertGreaterEqual(
            yaml.safe_load(workflow)['jobs']['test-shards']['timeout-minutes'],
            150,
        )
        self.assertNotRegex(analysis, r'flutter test\b|scripts/run_tests\.sh\b')
        self.assertIn('dart run scripts/checks/check_analyzer.dart', step(analysis, 'Analyze code'))
        self.assertEqual(workflow.count('scripts/ci/flutter_test_shard.py'), 1)
        self.assertIn('matrix.shard', step(shards, 'Run Flutter test shard'))
        self.assertIn('needs: [test-shards, test-extras, reader-browser]', job(workflow, 'test'))
        # These independent suites are intentional coverage, not duplicates.
        for name in (
            'Run real reader browser checks',
            'Run wakelock_plus VM tests',
            'Run wakelock_plus Chrome tests',
            'Run the vendored desktop preference store tests',
        ):
            self.assertTrue(step(unit, name))

    def test_analysis_provisions_script_guard_dependencies(self):
        analysis = job(WORKFLOW.read_text(), 'analyze')
        install = step(analysis, 'Install dependencies')
        for package in ('ruby', 'jq', 'patchelf', 'pkg-config', 'zstd', 'openssl'):
            self.assertIn(package, install.split())
        self.assertLess(analysis.index(install), analysis.index('Verify workflow and script guards'))
        node = step(analysis, 'Set up Node for packaging guard tests')
        self.assertIn('actions/setup-node@8fccf151e3ba8038c300f83b40c8fd1e94f9c5ce', node)
        self.assertIn("node-version: '22'", node)
        self.assertLess(analysis.index(node), analysis.index('Verify workflow and script guards'))

    def test_roku_private_connection_package_test_runs_in_guard_suite(self):
        guard_suite = (ROOT / 'scripts/ci_guard_checks.sh').read_text()
        self.assertIn('python3 -B roku/tests/test_private_connection_package.py', guard_suite)

    def test_reader_installs_chromium_system_libraries(self):
        reader = job(WORKFLOW.read_text(), 'reader-browser')
        install = step(reader, 'Install reader browser dependencies')
        self.assertIn('playwright install --with-deps chromium', install)
        self.assertIn('configure_hosted_apt.py', install)

    def test_required_runtime_receipts_are_not_bypassed(self):
        workflow = WORKFLOW.read_text()
        for name in ('linux-native-test', 'linux-packages', 'windows-native-test'):
            self.assertNotIn('PLEZY_VISUALIZER_REQUIRE_MILKRUST=OFF', job(workflow, name))
        cmake = (ROOT / 'native/visualizer/milkrust.cmake').read_text()
        self.assertIn('option(PLEZY_VISUALIZER_REQUIRE_MILKRUST "Require the bundled native visualization runtime" ON)', cmake)
        self.assertIn('Staged MilkRust runtime differs from the app source pin', cmake)
        self.assertIn('MilkRust runtime is missing:', cmake)


if __name__ == '__main__':
    unittest.main()
