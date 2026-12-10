import json
import os
from pathlib import Path
import signal
import subprocess
import tempfile
import unittest
from unittest.mock import patch

import build_apple_runtime as runtime
from test_apple_runtime_abi import macho


class AppleRuntimeEnvironmentTest(unittest.TestCase):
    def test_runtime_recipe_accepts_a_symlinked_macos_tmp_checkout(self):
        expected = runtime.runtime_recipe_sha256()
        with tempfile.TemporaryDirectory() as directory:
            alias = Path(directory) / 'repo'
            alias.symlink_to(runtime.ROOT, target_is_directory=True)
            with patch.object(runtime, '__file__', str(alias / 'tools/dv-engine/build_apple_runtime.py')):
                self.assertEqual(runtime.runtime_recipe_sha256(), expected)

    def test_staging_keeps_the_embeddable_runtime_after_removing_build_scratch(self):
        with tempfile.TemporaryDirectory() as directory:
            stage = Path(directory) / 'stage'
            provenance = {
                'sdk': 'iphonesimulator', 'configuration': 'Debug', 'architectures': ['arm64'],
                'lock_sha256': runtime.hashlib.sha256(runtime.ADAPTER_LOCK.read_bytes()).hexdigest(),
                'recipe_sha256': runtime.runtime_recipe_sha256(),
            }

            def build(work, sdk, configuration, architectures):
                self.assertEqual((sdk, configuration, architectures), ('iphonesimulator', 'Debug', ['arm64']))
                products = work / 'Products'
                framework = products / 'PlezyNGDVRuntime.framework'
                framework.mkdir(parents=True)
                (framework / 'PlezyNGDVRuntime').write_bytes(macho())
                dependency = products / 'PackageFrameworks/PlezyNGDVRuntimeAPI.framework'
                dependency.mkdir(parents=True)
                (dependency / 'PlezyNGDVRuntimeAPI').write_bytes(macho(names=(), image='PlezyNGDVRuntimeAPI'))
                static = products / 'PackageFrameworks/PlezyNGDVRuntimeImplementation.framework'
                static.mkdir()
                (static / 'PlezyNGDVRuntimeImplementation').write_bytes(b'!<arch>\nimplementation')
                (products / 'PlezyNGDVRuntime-Licenses').mkdir()
                provenance['linkage'] = runtime.verify_product_abi(products, 'Debug')
                (products / 'PlezyNGDVRuntime.provenance.json').write_text(json.dumps(provenance))
                return products

            with patch.object(runtime, 'build', side_effect=build) as compiler:
                runtime.stage_runtime(stage, 'iphonesimulator', 'Debug', ['arm64'])
            compiler.assert_called_once()
            self.assertEqual(list(stage.parent.iterdir()), [stage])
            runtime.verify_staged_runtime(stage, 'iphonesimulator', 'Debug', ['arm64'])
            with self.assertRaisesRegex(ValueError, 'differs from the requested build'):
                runtime.verify_staged_runtime(stage, 'iphonesimulator', 'Release', ['arm64'])
            app = stage.parent / 'Pleazyng.app'
            runtime.embed(stage, app / 'Frameworks', app, sign=False)
            self.assertEqual((app / 'Frameworks/PlezyNGDVRuntime.framework/PlezyNGDVRuntime').read_bytes(),
                             macho())
            self.assertTrue((app / 'Frameworks/PlezyNGDVRuntimeAPI.framework').is_dir())
            self.assertFalse((app / 'Frameworks/PlezyNGDVRuntimeImplementation.framework').exists())
            binary = stage / 'PlezyNGDVRuntime.framework/PlezyNGDVRuntime'
            binary.write_bytes(macho(code=b'edit'))
            with self.assertRaisesRegex(ValueError, 'linked-code receipt'):
                runtime.verify_staged_runtime(stage, 'iphonesimulator', 'Debug', ['arm64'])

    def test_copied_read_only_framework_becomes_signable_without_changing_bytes_or_symlink_targets(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            framework = root / 'Fixture.framework'
            framework.mkdir()
            binary = framework / 'Fixture'
            binary.write_bytes(b'unchanged Mach-O fixture')
            binary.chmod(0o444)
            outside = root / 'outside'
            outside.write_bytes(b'not our copied framework')
            outside.chmod(0o444)
            (framework / 'external-link').symlink_to(outside)
            framework.chmod(0o555)
            runtime.make_framework_writable(framework)
            self.assertEqual(binary.read_bytes(), b'unchanged Mach-O fixture')
            self.assertEqual(binary.stat().st_mode & 0o777, 0o644)
            self.assertEqual(framework.stat().st_mode & 0o777, 0o755)
            self.assertEqual(outside.stat().st_mode & 0o777, 0o444)
            self.assertTrue((framework / 'external-link').is_symlink())

    def test_framework_root_symlink_is_refused(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / 'real').mkdir()
            (root / 'alias').symlink_to(root / 'real', target_is_directory=True)
            with self.assertRaisesRegex(ValueError, 'owned copied'):
                runtime.make_framework_writable(root / 'alias')

    def test_compile_metadata_cleanup_preserves_runtime_resources_and_external_symlinks(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            framework = root / 'Fixture.framework'
            version = framework / 'Versions/A'
            (version / 'Headers').mkdir(parents=True)
            (version / 'Modules').mkdir()
            (version / 'Resources/Headers').mkdir(parents=True)
            (version / 'Headers/API.h').write_bytes(b'compile header')
            (version / 'Modules/API.swiftinterface').write_bytes(b'compile module')
            (version / 'Resources/Headers/asset').write_bytes(b'runtime resource')
            binary = version / 'Fixture'
            binary.write_bytes(b'unchanged runtime')
            outside = root / 'outside'
            outside.mkdir()
            (outside / 'private.h').write_bytes(b'never follow')
            (framework / 'Headers').symlink_to('Versions/A/Headers')
            (framework / 'PrivateHeaders').symlink_to(outside)
            removed = runtime.prune_compile_metadata(framework)
            self.assertEqual(sum(item['bytes'] for item in removed), 28)
            self.assertEqual(binary.read_bytes(), b'unchanged runtime')
            self.assertEqual((version / 'Resources/Headers/asset').read_bytes(), b'runtime resource')
            self.assertEqual((outside / 'private.h').read_bytes(), b'never follow')
            self.assertFalse((version / 'Headers').exists())
            self.assertFalse((version / 'Modules').exists())
            self.assertFalse((framework / 'PrivateHeaders').is_symlink())

    def test_package_graph_abort_retries_build_once_with_cached_checkouts(self):
        with tempfile.TemporaryDirectory() as directory:
            work = Path(directory)
            checkout = work / 'SourcePackages/checkouts/AetherEngine'
            checkout.mkdir(parents=True)
            partial = work / 'DerivedData/partial'
            partial.mkdir(parents=True)
            failure = subprocess.CalledProcessError(-signal.SIGABRT, ['xcodebuild'])
            with patch('build_apple_runtime.apply_aether_xcode26_patch', side_effect=(False, True)), \
                    patch('build_apple_runtime.run', side_effect=(failure, None)) as mocked:
                runtime.build_runtime(['xcodebuild'], work, ['arm64'], {'PATH': '/tools'})
            self.assertEqual(mocked.call_count, 2)
            self.assertTrue(checkout.is_dir())
            self.assertFalse((work / 'DerivedData').exists())
            self.assertEqual(mocked.call_args_list[0].args[0], mocked.call_args_list[1].args[0])

    def test_ordinary_nested_build_failure_is_not_retried(self):
        with tempfile.TemporaryDirectory() as directory:
            failure = subprocess.CalledProcessError(65, ['xcodebuild'])
            with patch('build_apple_runtime.apply_aether_xcode26_patch', return_value=False), \
                    patch('build_apple_runtime.run', side_effect=failure) as mocked:
                with self.assertRaises(subprocess.CalledProcessError):
                    runtime.build_runtime(['xcodebuild'], Path(directory), ['arm64'], {})
            mocked.assert_called_once()

    def test_swift_62_compile_failure_applies_upstream_patch_and_retries(self):
        with tempfile.TemporaryDirectory() as directory:
            failure = subprocess.CalledProcessError(65, ['xcodebuild'])
            with patch('build_apple_runtime.apply_aether_xcode26_patch', side_effect=(False, True)), \
                    patch('build_apple_runtime.run', side_effect=(failure, None)) as mocked:
                runtime.build_runtime(['xcodebuild'], Path(directory), ['arm64'], {})
            self.assertEqual(mocked.call_count, 2)

    def test_discards_outer_app_settings_but_keeps_execution_and_fetch_settings(self):
        keep = {
            'HOME': '/Users/builder', 'PATH': '/opt/homebrew/bin:/usr/bin',
            'TMPDIR': '/task/tmp', 'DEVELOPER_DIR': '/Applications/Xcode.app/Contents/Developer',
            'SSH_AUTH_SOCK': '/private/agent.sock', 'LANG': 'en_US.UTF-8',
            'LC_ALL': 'en_US.UTF-8', 'HTTPS_PROXY': 'https://proxy.invalid',
            'SSL_CERT_FILE': '/task/ca.pem', 'GIT_SSH_COMMAND': 'ssh -F /task/config',
        }
        outer = {
            'EXECUTABLE_DEBUG_DYLIB_PATH': 'Pleazyng.app/Pleazyng.debug.dylib',
            'EXECUTABLE_BLANK_INJECTION_DYLIB_PATH': 'Pleazyng.app/__preview.dylib',
            'EXECUTABLE_DEBUG_DYLIB_INSTALL_NAME': '@rpath/Pleazyng.debug.dylib',
            'ENABLE_DEBUG_DYLIB': 'YES', 'PRODUCT_NAME': 'Pleazyng',
            'SDKROOT': '/outer/SDK', 'ARCHS': 'wrong-arch', 'CC': '/outer/compiler',
            'SWIFT_EXEC': '/outer/swift', 'OTHER_LDFLAGS': '-lOuter',
            'XCODE_XCCONFIG_FILE': '/outer/override.xcconfig',
            'TARGET_BUILD_DIR': '/outer/products', 'EXPANDED_CODE_SIGN_IDENTITY': 'outer-identity',
        }
        base = {**keep, **outer}
        result = runtime.build_environment(base)
        self.assertEqual({key: result[key] for key in keep}, keep)
        self.assertTrue(outer.keys().isdisjoint(result))
        self.assertEqual(base, {**keep, **outer})

    def test_appends_lfs_configuration_without_mutating_parent(self):
        base = {'GIT_CONFIG_COUNT': '1', 'GIT_CONFIG_KEY_0': 'url.https://mirror/.insteadOf',
                'GIT_CONFIG_VALUE_0': 'https://github.com/'}
        before = dict(base)
        env = runtime.build_environment(base)
        self.assertEqual(base, before)
        self.assertEqual(env['GIT_CONFIG_COUNT'], '5')
        self.assertEqual(env['GIT_CONFIG_KEY_0'], base['GIT_CONFIG_KEY_0'])
        self.assertEqual(env['GIT_CONFIG_KEY_1'], 'filter.lfs.process')
        self.assertEqual(env['GIT_CONFIG_VALUE_1'], 'git-lfs filter-process')
        self.assertEqual(env['GIT_CONFIG_VALUE_2'], 'true')
        self.assertEqual(runtime.build_environment(base), env)

    @patch('build_apple_runtime.platform.system', return_value='Darwin')
    @patch('build_apple_runtime.shutil.which', return_value='/tool')
    def test_generator_resolver_and_compiler_share_isolation_and_preserve_parent(self, *_):
        with tempfile.TemporaryDirectory() as directory:
            work = Path(directory)
            parent = {'PATH': '/tools', 'HOME': '/builder',
                      'EXECUTABLE_DEBUG_DYLIB_PATH': 'Pleazyng.app/Pleazyng.debug.dylib',
                      'EXPANDED_CODE_SIGN_IDENTITY': 'outer-identity'}
            products = work / 'DerivedData/Build/Products/Debug-iphonesimulator'

            def run(command, **kwargs):
                if command[-1] == 'build':
                    framework = products / 'PlezyNGDVRuntime.framework'
                    framework.mkdir(parents=True)
                    (framework / 'PlezyNGDVRuntime').write_bytes(macho())
                    for name in ('AetherEngine', 'FFmpegBuild', 'LibDovi'):
                        checkout = work / 'SourcePackages/checkouts' / name
                        checkout.mkdir(parents=True, exist_ok=True)
                        (checkout / 'LICENSE').write_text(name + ' notice')

            with patch.dict(os.environ, parent, clear=True), \
                    patch('build_apple_runtime.apply_aether_xcode26_patch', side_effect=(False, True)), \
                    patch('build_apple_runtime.run', side_effect=run) as mocked:
                self.assertEqual(runtime.build(work, 'iphonesimulator', 'Debug', ['arm64']), products)
                self.assertEqual(dict(os.environ), parent)
            self.assertEqual(mocked.call_count, 3)
            for call in mocked.call_args_list:
                self.assertNotIn('EXECUTABLE_DEBUG_DYLIB_PATH', call.kwargs['env'])
                self.assertNotIn('EXPANDED_CODE_SIGN_IDENTITY', call.kwargs['env'])
                self.assertEqual(call.kwargs['env']['HOME'], '/builder')
                self.assertEqual(call.kwargs['env']['GIT_CONFIG_COUNT'], '4')
            command = mocked.call_args_list[-1].args[0]
            self.assertNotIn('-resolvePackageDependencies', command)
            self.assertIn('ARCHS=arm64', command)
            self.assertIn('CODE_SIGNING_ALLOWED=NO', command)
            self.assertIn('-onlyUsePackageVersionsFromResolvedFile', command)
            self.assertIn('-disablePackageRepositoryCache', command)
            spec = json.loads((work / 'project.json').read_text())
            target = spec['targets']['PlezyNGDVRuntime']
            self.assertEqual(target['dependencies'],
                             [{'package': 'Runtime', 'product': 'PlezyNGDVRuntimeImplementation'}])
            settings = target['settings']
            self.assertNotIn('EXPORTED_SYMBOLS_FILE', spec['settings']['base'])
            self.assertNotIn('EXPORTED_SYMBOLS_FILE', settings['base'])
            self.assertEqual(settings['configs']['Release']['EXPORTED_SYMBOLS_FILE'],
                             str(runtime.apple_runtime_abi.EXPORTS_FILE))
            self.assertEqual(settings['base']['DEAD_CODE_STRIPPING'], 'YES')
            self.assertEqual(settings['base']['CURRENT_PROJECT_VERSION'], '1')
            self.assertEqual(settings['base']['MARKETING_VERSION'], '1.0')
            for symbol in runtime.apple_runtime_abi.required_exports():
                self.assertIn(f'-Wl,-u,{symbol}', settings['base']['OTHER_LDFLAGS'])
            provenance = json.loads((products / 'PlezyNGDVRuntime.provenance.json').read_text())
            self.assertEqual(provenance['traits'], ['DualLayerDolbyVision'])
            self.assertEqual(provenance['qualification'], 'unqualified')
            self.assertEqual(provenance['linkage']['export_policy'], 'unrestricted-debug')
            self.assertEqual(provenance['recipe_sha256'], runtime.runtime_recipe_sha256())
            self.assertEqual(len(list((products / 'PlezyNGDVRuntime-Licenses').iterdir())), 3)

    def test_conflicting_product_frameworks_are_not_silently_selected(self):
        with tempfile.TemporaryDirectory() as directory:
            products = Path(directory)
            (products / 'PlezyNGDVRuntime.framework').mkdir()
            (products / 'PackageFrameworks/PlezyNGDVRuntime.framework').mkdir(parents=True)
            with self.assertRaisesRegex(ValueError, 'duplicate Apple runtime framework'):
                runtime.product_frameworks(products)


if __name__ == '__main__':
    unittest.main()
