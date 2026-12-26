#!/usr/bin/env python3

from __future__ import annotations

from contextlib import redirect_stderr, redirect_stdout
from dataclasses import replace
import io
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import MagicMock, patch

sys.path.insert(0, str(Path(__file__).resolve().parent))

import run_maestro  # noqa: E402
import run_maestro_ci  # noqa: E402
import prepare_maestro_media  # noqa: E402


ROOT_DIR = Path(__file__).resolve().parents[2]
REGRESSION_FLOWS_DIR = ROOT_DIR / ".maestro/regression_flows"


def _registered_regression_flows(
    targets: dict[str, tuple[tuple[str, ...], ...]],
) -> set[str]:
    registered = set()
    for recipes in targets.values():
        for arguments in recipes:
            flow_target = run_maestro.parse_config(arguments, {}).flow_target
            if flow_target.parent == REGRESSION_FLOWS_DIR:
                registered.add(flow_target.relative_to(ROOT_DIR).as_posix())
    return registered


class PrepareMaestroMediaTests(unittest.TestCase):
    def test_extend_file_repeats_and_atomically_replaces_short_fixture(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary) / "Maestro Movie.mp4"
            path.write_bytes(b"short fixture")

            def write_extended_fixture(command: list[str], *, check: bool) -> None:
                self.assertTrue(check)
                Path(command[-1]).write_bytes(b"extended fixture")

            with (
                patch.object(prepare_maestro_media.shutil, "which", return_value="/usr/bin/ffmpeg"),
                patch.object(prepare_maestro_media, "_duration", side_effect=[30, 30, 305]),
                patch.object(prepare_maestro_media.subprocess, "run", side_effect=write_extended_fixture) as run,
            ):
                prepare_maestro_media.extend_media_file(path, duration=300)

            command = run.call_args.args[0]
            self.assertEqual(command[command.index("-stream_loop") + 1], "10")
            self.assertIn("-c", command)
            self.assertIn("copy", command)
            self.assertEqual(path.read_bytes(), b"extended fixture")
            self.assertEqual(list(Path(temporary).iterdir()), [path])


class ParseConfigTests(unittest.TestCase):
    def test_fixture_image_scripts_import_in_their_copied_environment(self) -> None:
        dockerfile = (ROOT_DIR / '.maestro/jellyfin-demo/Dockerfile').read_text()
        with tempfile.TemporaryDirectory() as temporary:
            stage = Path(temporary)
            for line in dockerfile.splitlines():
                if line.startswith('COPY scripts/maestro/'):
                    for source in line.split()[1:-1]:
                        shutil.copy2(ROOT_DIR / source, stage)
            for script in ('maestro_real_jellyfin.py', 'prepare_maestro_media.py'):
                with self.subTest(script=script):
                    # Isolated Python excludes even the script directory; add
                    # only the image's copied directory, never this checkout.
                    result = subprocess.run(
                        [sys.executable, '-I', '-c',
                         'import runpy,sys; sys.path.insert(0,sys.argv[1]); '
                         'sys.argv=[sys.argv[2],"--help"]; runpy.run_path(sys.argv[0],run_name="__main__")',
                         str(stage), str(stage / script)],
                        cwd=stage, capture_output=True, text=True,
                    )
                    self.assertEqual(result.returncode, 0, result.stderr)

    def test_flows_launch_the_installed_application(self) -> None:
        android = (ROOT_DIR / 'android/app/build.gradle.kts').read_text()
        application_id = re.search(r'applicationId = "([^"]+)"', android).group(1)
        self.assertEqual(run_maestro.APP_ID, application_id)
        flows = list((ROOT_DIR / '.maestro').rglob('*.yaml'))
        self.assertTrue(flows)
        checked = 0
        for flow in flows:
            for app_id in re.findall(r'^\s*appId:\s*(\S+)', flow.read_text(), re.MULTILINE):
                with self.subTest(flow=flow.relative_to(ROOT_DIR)):
                    self.assertEqual(app_id, application_id)
                checked += 1
        self.assertGreater(checked, 0)

    def test_ipad_fresh_install_flow_uses_the_prelaunched_app(self) -> None:
        flow = (ROOT_DIR / '.maestro/ios/01_auth_ipad.yaml').read_text()
        self.assertNotIn('launchApp:', flow)
        self.assertNotIn('clearState:', flow)
        for step in (
            'visible: "(?s)^(?:Sign in with Plex|Wait).*"',
            'assertVisible: "Show QR Code"',
            'assertVisible: "Connect to Jellyfin"',
            'tapOn: "Connect to Jellyfin"',
            'assertVisible: "Find server"',
        ):
            self.assertIn(step, flow)
        self.assertIn('visible: "Add Jellyfin server"', flow)
        self.assertIn('timeout: 60000', flow)

    def test_playback_settings_flow_opens_advanced_player_controls(self) -> None:
        flow = (ROOT_DIR / '.maestro/subflows/settings_deep_checks.yaml').read_text()
        find_advanced = flow.index('- repeat:\n    times: 16')
        assert_advanced = flow.index('- assertVisible: "(?s)^Advanced.*"', find_advanced)
        open_advanced = flow.index('- tapOn: "Advanced"', assert_advanced)
        scroll_player = flow.index(
            '- scrollUntilVisible:\n    element: "(?s)^Player Backend.*"', open_advanced
        )
        assert_player = flow.index('- assertVisible: "(?s)^Player Backend.*"', scroll_player)
        wait_for_player = flow.index('timeout: 30000', scroll_player)
        self.assertIn('notVisible: "(?s)^Advanced.*"', flow[find_advanced:assert_advanced])
        self.assertIn('direction: DOWN', flow[scroll_player:assert_player])
        self.assertLess(find_advanced, assert_advanced)
        self.assertLess(assert_advanced, open_advanced)
        self.assertLess(open_advanced, scroll_player)
        self.assertLess(scroll_player, assert_player)
        self.assertLess(scroll_player, wait_for_player)
        self.assertLess(wait_for_player, assert_player)
        find_subtitles = flow.index(
            '- scrollUntilVisible:\n    element: "(?s)^Subtitle Styling.*"', assert_player
        )
        find_seek = flow.index(
            '- scrollUntilVisible:\n    element: "(?s)^Seek & Timing.*"', find_subtitles
        )
        self.assertIn('direction: UP', flow[find_subtitles:find_seek])
        self.assertIn('direction: DOWN', flow[find_seek:])

    def test_codec_sample_reveals_controls_after_pause_and_checks_play_action(self) -> None:
        flow = (ROOT_DIR / '.maestro/subflows/open_codec_sample.yaml').read_text()
        play = flow.index('text: "Play"')
        wait_for_player = flow.index('notVisible: "Overview"')
        pause = flow.index('visible: "Pause"', wait_for_player)
        stop = flow.index('text: "Pause"', pause)
        reveal_controls = flow.index('file: reveal_playback_controls.yaml', stop)
        confirm_play = flow.index('visible: "Play"', reveal_controls)
        open_tracks = flow.index('- tapOn:\n    text: "(?s)^.*Audio & Subtitles$"')
        self.assertLess(play, wait_for_player)
        self.assertLess(wait_for_player, pause)
        self.assertLess(pause, stop)
        self.assertLess(stop, reveal_controls)
        self.assertLess(reveal_controls, confirm_play)
        self.assertLess(confirm_play, open_tracks)
        self.assertLess(reveal_controls, open_tracks)
        self.assertLess(wait_for_player, open_tracks)
        self.assertIn("timeout: 60000", flow[pause:stop])
        self.assertNotIn('visible: "Paused"', flow)
        self.assertIn('waitToSettleTimeoutMs: 0', flow[play:open_tracks])
        self.assertIn('waitToSettleTimeoutMs: 0', flow[open_tracks:])
        self.assertNotIn('- tapOn: "Show playback controls"', flow)

    def test_tv_library_focus_setup_opens_force_tv_mode_from_general_settings(self) -> None:
        flow = (ROOT_DIR / '.maestro/subflows/onboard_jellyfin_tv.yaml').read_text()
        general = flow.index('tapOn: "(?s)^General.*"')
        find_tv_mode = flow.index('element: "(?s)^Force TV mode.*"', general)
        select_tv_mode = flow.index('tapOn: "(?s)^Force TV mode.*"', find_tv_mode)

        self.assertLess(general, find_tv_mode)
        self.assertLess(find_tv_mode, select_tv_mode)
        self.assertIn('direction: DOWN', flow[find_tv_mode:select_tv_mode])
        self.assertNotIn('tapOn: "(?s)^Appearance.*"', flow)

    def test_fold_source_qa_uses_same_commit_with_maestro_timing(self) -> None:
        workflow = (ROOT_DIR / '.github/workflows/foldable-android.yml').read_text()
        self.assertIn('source_sha:', workflow)
        self.assertIn(
            'ref: ${{ inputs.build_source && needs.source.outputs.source_sha || github.sha }}',
            workflow,
        )
        self.assertIn("source_sha: ${{ inputs.build_source && needs.source.outputs.source_sha || '' }}", workflow)
        self.assertIn('[[ "$(git rev-parse HEAD)" == "$SOURCE_SHA" ]]', workflow)
        self.assertIn('--dart-define=PLEZY_MAESTRO_E2E=true', workflow)
        self.assertIn('pleazyng-maestro.apk', workflow)
        self.assertIn('MAESTRO_APK_PATH:', workflow)
        self.assertIn('actions: read', workflow)
        self.assertIn('contents: read', workflow)
        self.assertIn('adb -s emulator-5554 uninstall org.snapetech.pleazyng', workflow)

    def test_automotive_variants_use_native_host_architecture_emulators(self) -> None:
        orchestrator = (ROOT_DIR / '.github/workflows/foldable-android.yml').read_text()
        workflow = (
            ROOT_DIR / '.github/workflows/android-automotive-interactive-qa.yml'
        ).read_text()
        self.assertIn('automotive-universal', orchestrator)
        self.assertIn(
            "variant: ${{ inputs.target == 'automotive-universal'", orchestrator
        )
        self.assertIn("include: ${{ fromJSON(inputs.variant == 'universal'", workflow)
        self.assertNotIn("inputs.variant == matrix.variant", workflow)
        self.assertIn("runs-on: ${{ matrix.runner }}", workflow)
        self.assertIn('"variant":"universal","runner":"ubuntu-24.04"', workflow)
        self.assertIn('"variant":"amazon","runner":"macos-26"', workflow)
        self.assertIn('system-images;android-36.1;android-automotive;x86_64', workflow)
        self.assertIn(
            'system-images;android-36.1;android-automotive;arm64-v8a', workflow
        )
        self.assertIn('test -c /dev/kvm', workflow)
        self.assertIn('test "$(uname -m)" = arm64', workflow)
        self.assertIn('emulator_args+=(-accel on)', workflow)
        self.assertIn('ANDROID_I_WANT_MY_TCG=yes', workflow)
        self.assertIn('emulator_args+=(-accel off -feature -HVF)', workflow)

    def test_connector_flow_covers_categories_and_service_settings(self) -> None:
        flow = (ROOT_DIR / '.maestro/subflows/settings_deep_checks.yaml').read_text()
        for category, entry, card_title in (
            ('Files & storage', 'WebDAV', 'WebDAV / Nextcloud'),
            ('Reading & audio', 'Audiobookshelf', 'Audiobookshelf'),
            ('Reading & audio', 'Podcasts', 'Podcasts'),
            ('Tracking & requests', 'Trakt', 'Trakt'),
            ('Tracking & requests', 'MyAnimeList', 'MyAnimeList'),
            ('Tracking & requests', 'Seerr', 'Seerr'),
            ('Games', 'Games', 'Games'),
            ('Cloud streaming', 'Stremio-compatible add-ons', 'Stremio-compatible add-ons'),
            ('Servers & live TV', 'Jellyfin', 'Jellyfin'),
        ):
            select = flow.index(f'- tapOn: "{category}"')
            expected = (
                '(?s)^Connected.*Jellyfin.*'
                if entry == 'Jellyfin'
                else f'(?s)^.*?, (?:Add|Connect|Open|Manage|Set up|View requirements), {card_title}$'
            )
            assert_entry = flow.index(f'- assertVisible: "{expected}"', select)
            self.assertLess(select, assert_entry)
        cloud_select = flow.index('- tapOn: "Cloud streaming"')
        stremio = (
            '(?s)^.*?, (?:Add|Connect|Open|Manage|Set up|View requirements), '
            'Stremio-compatible add-ons$'
        )
        cloud_scroll = flow.index(
            f'- repeat:\n    times: 16\n    while:\n      notVisible: "{stremio}"',
            cloud_select,
        )
        cloud_assert = flow.index(f'- assertVisible: "{stremio}"', cloud_scroll)
        servers_scroll = flow.index(
            '- scrollUntilVisible:\n    element: "(?s)^Servers & live TV.*"\n    direction: UP',
            cloud_assert,
        )
        servers_select = flow.index('- tapOn: "Servers & live TV"', servers_scroll)
        self.assertLess(cloud_select, cloud_scroll)
        self.assertLess(cloud_scroll, cloud_assert)
        self.assertIn('''      - swipe:
          start: 50%, 80%
          end: 50%, 40%
          duration: 400
      - waitForAnimationToEnd:
          timeout: 1500''', flow[cloud_scroll:cloud_assert])
        self.assertLess(cloud_assert, servers_scroll)
        self.assertLess(servers_scroll, servers_select)
        self.assertIn('visible: "Connectors"', flow)
        self.assertIn('tapOn: "Service settings"', flow)
        for card in ('Podcasts', 'MyAnimeList', 'Seerr'):
            self.assertIn(
                f'- scrollUntilVisible:\n    element: "(?s)^.*?, '
                f'(?:Add|Connect|Open|Manage|Set up|View requirements), {card}$"\n'
                '    direction: DOWN',
                flow,
            )
        self.assertIn('(?s)^User-hosted relay.*', flow)
        self.assertIn('(?s)^Linked catalog titles.*', flow)

    def test_tv_device_onboarding_accepts_tv_jellyfin_label(self) -> None:
        flow = (ROOT_DIR / '.maestro/subflows/onboard_jellyfin_tv_device.yaml').read_text()
        self.assertIn('Connect to Jellyfin|Jellyfin or Emby|Wait', flow)
        self.assertIn('Connect to Jellyfin|Jellyfin or Emby', flow)
        chooser = flow.index('visible: "Which kind of server?"')
        chooser_tap = flow.index('- tapOn: "(?s)^Connect to Jellyfin.*"', chooser)
        form = flow.index('visible: "Add Jellyfin server"', chooser_tap)
        self.assertLess(chooser, chooser_tap)
        self.assertLess(chooser_tap, form)
        self.assertIn('file: finish_jellyfin_tv_server_form.yaml', flow)
        self.assertNotIn('tapOn: "Find server"', flow)

        form_flow = (ROOT_DIR / '.maestro/subflows/finish_jellyfin_tv_server_form.yaml').read_text()
        self.assertEqual(form_flow.count('pressKey: "Remote Dpad Down"'), 5)
        self.assertEqual(form_flow.count('pressKey: "Remote Dpad Left"'), 2)
        self.assertEqual(form_flow.count('pressKey: "Remote Dpad Center"'), 4)
        self.assertEqual(form_flow.count('focused: true'), 8)
        self.assertNotIn('tapOn: "Allow HTTP"', form_flow)
        address_input = form_flow.index('- inputText: ${JELLYFIN_URL}')
        first_next = form_flow.index('- tapOn: "Next field"', address_input)
        user_key_positions = [form_flow.index(f'- tapOn: "{key}"', first_next) for key in 'maestro']
        user_assertion = form_flow.index(r'(?s)^User name\\nUser name\\nmaestro$', first_next)
        second_next = form_flow.index('- tapOn: "Next field"', user_assertion)
        password_key_positions = [form_flow.index(f'- tapOn: "{key}"', second_next) for key in 'maestro']
        password_done = form_flow.index('- tapOn: "Done"', password_key_positions[-1])
        address_assertion = form_flow.index('- assertVisible:', password_done)
        connect = form_flow.index('- tapOn: "(?s)^Connect.*"')
        self.assertLess(address_input, first_next)
        self.assertEqual(user_key_positions, sorted(user_key_positions))
        self.assertLess(user_key_positions[-1], user_assertion)
        self.assertEqual(password_key_positions, sorted(password_key_positions))
        self.assertLess(user_assertion, second_next)
        self.assertLess(password_key_positions[-1], password_done)
        self.assertLess(password_done, connect)
        self.assertLess(address_assertion, connect)
        self.assertIn('assertVisible: "(?s)^Server address\\\\nServer address\\\\n${JELLYFIN_URL}$"', form_flow[address_assertion:connect])
        quick_connect = form_flow.index('visible: "Waiting for you to approve this TV"')
        password_fallback = form_flow.index('text: "(?s)^Use a password instead.*"', quick_connect)
        connect_focus = form_flow.index('text: "(?s)^Connect.*"', password_fallback)
        retry_sign_in = form_flow.index('- pressKey: "Remote Dpad Center"', connect_focus)
        password_path = form_flow[password_fallback:retry_sign_in]
        self.assertEqual(password_path.count('focused: true'), 6)
        self.assertIn('pressKey: "Remote Dpad Left"', password_path)
        self.assertEqual(password_path.count('pressKey: "Remote Dpad Down"'), 3)
        self.assertLess(
            password_path.index('text: "(?s)^Use Quick Connect.*"'),
            password_path.index('text: "(?s)^Connect.*"'),
        )
        self.assertLess(quick_connect, password_fallback)

    def test_tv_settings_flow_navigates_the_current_category_panes(self) -> None:
        flow = (REGRESSION_FLOWS_DIR / "10_tv_settings_navigation.yaml").read_text()
        open_settings = flow.index('visible: "Settings"')
        repeat_start = flow.index("- repeat:", open_settings)
        repeat_end = flow.index('- extendedWaitUntil:', repeat_start)
        rail_navigation = flow[repeat_start:repeat_end]
        self.assertIn("times: 24", rail_navigation)
        self.assertIn("while:", rail_navigation)
        self.assertIn("notVisible:", rail_navigation)
        self.assertEqual(rail_navigation.count('pressKey: "Remote Dpad Down"'), 1)
        self.assertNotIn('pressKey: "Remote Dpad Center"', rail_navigation)
        self.assertIn('focused: true', rail_navigation)
        self.assertIn('pressKey: "Remote Dpad Center"', flow[repeat_end:])
        for label in (
            "(?s)^Playback.*",
            "(?s)^Servers and connections.*",
            "(?s)^Services and accounts.*",
        ):
            self.assertIn(f'text: "{label}"', flow)
        for label in (
            "(?s)^When I press Play.*",
            "(?s)^Quality at home.*",
            "Maestro Movies",
            "(?s)^Maestro Shows.*",
            "(?s)^Seerr requests.*",
            "(?s)^MyAnimeList.*",
        ):
            self.assertIn(f'"{label}"', flow)
        self.assertEqual(flow.count('pressKey: "Remote Dpad Right"'), 3)
        self.assertGreaterEqual(flow.count('- pressKey: "back"'), 5)
        self.assertNotIn('tapOn:', flow)
        self.assertNotIn('inputText:', flow)

    def test_music_flow_matches_artist_cards_with_runtime_labels(self) -> None:
        flow = (ROOT_DIR / ".maestro/real_flows/02_music_browse.yaml").read_text()
        self.assertEqual(flow.count('visible: "(?s)^Maestro Artist.*"'), 2)

    def test_auth_flow_waits_for_the_server_form_back_transition(self) -> None:
        flow = (ROOT_DIR / ".maestro/flows/01_auth.yaml").read_text()
        choice = '(?s)^Connect to Jellyfin.*'
        entry = flow[
            flow.index(f'assertVisible: "{choice}"') : flow.index(
                'visible: "(?s)^Server URLs.*"'
            )
        ]
        self.assertIn("maxRetries: 1", entry)
        self.assertIn(f'tapOn: "{choice}"', entry)
        self.assertIn('visible: "Add Jellyfin server"', entry)
        self.assertIn('visible: "(?s)^Server address.*"', flow)
        back = flow.index('text: "Back"\n          leftOf: "Add Jellyfin server"')
        animation_wait = flow.index("waitForAnimationToEnd:", back)
        home_assertion = flow.index('visible: "(?s)^(?:Sign in with Plex|Plex).*"', animation_wait)
        self.assertLess(back, animation_wait)
        self.assertLess(animation_wait, home_assertion)
        self.assertIn('timeout: 10000', flow[home_assertion:])

    def test_ipad_auth_flow_waits_for_the_server_form_back_transition(self) -> None:
        flow = (ROOT_DIR / ".maestro/ios/01_auth_ipad.yaml").read_text()
        back = flow.index('    text: "Back"\n    leftOf: "Add Jellyfin server"')
        animation_wait = flow.index("waitForAnimationToEnd:", back)
        home_wait = flow.index('visible: "Sign in with Plex"', animation_wait)

        self.assertLess(back, animation_wait)
        self.assertLess(animation_wait, home_wait)
        self.assertIn("timeout: 10000", flow[home_wait:])

    def test_ipad_auth_flow_waits_for_form_before_optional_keyboard_dismissal(self) -> None:
        flow = (ROOT_DIR / ".maestro/ios/01_auth_ipad.yaml").read_text()
        entry = flow[
            flow.index('assertVisible: "Connect to Jellyfin"') : flow.index(
                'assertVisible: "(?s)Server URLs.*"'
            )
        ]
        self.assertIn('tapOn: "Connect to Jellyfin"', entry)
        self.assertIn('visible: "Add Jellyfin server"', entry)
        connect = entry.index('tapOn: "Connect to Jellyfin"')
        form_wait = entry.index('visible: "Add Jellyfin server"', connect)
        hide_keyboard = entry.index('text: "Hide keyboard"', form_wait)
        self.assertLess(connect, hide_keyboard)
        self.assertLess(form_wait, hide_keyboard)
        self.assertIn("optional: true", entry[hide_keyboard:])
        self.assertNotIn("- hideKeyboard", entry)
        self.assertNotIn("maxRetries:", entry)
        self.assertIn('leftOf: "Add Jellyfin server"', flow)
        self.assertIn('above: "Find server"', flow)

    def test_logout_flow_matches_the_current_confirmation_copy(self) -> None:
        flow = (ROOT_DIR / ".maestro/flows/08_logout.yaml").read_text()
        confirmation = "Log out of all profiles on this device?"
        self.assertEqual(flow.count(confirmation), 2)
        self.assertNotIn("Are you sure you want to log out?", flow)
        self.assertIn('visible: "(?s)^(?:Sign in with Plex|Plex).*"', flow)
        self.assertIn('- tapOn: "Log out"', flow)
        self.assertNotIn('text: "Log out"\n    below:', flow)
        ready = flow.index(
            'visible: "(?s)^(?:Sign in with Plex|Plex|Discover|Home.*|Recently Added.*)$"'
        )
        onboard = flow.index('when:\n      visible: "(?s)^(?:Sign in with Plex|Plex).*"')
        self.assertLess(ready, onboard)
        self.assertIn(confirmation, (ROOT_DIR / "lib/i18n/en.i18n.json").read_text())

    def test_basic_defaults(self) -> None:
        config = run_maestro.parse_config([], {})

        self.assertEqual(config.command, "basic")
        self.assertEqual(config.flow_target, run_maestro.ROOT_DIR / ".maestro")
        self.assertIsNone(config.maestro_config)
        self.assertFalse(config.use_adb_reverse)
        self.assertFalse(config.uninstall_before_install)

    def test_suite_presets_replace_shell_wrappers(self) -> None:
        catalog = run_maestro.parse_config(["catalog"], {})
        media = run_maestro.parse_config(["media"], {})

        self.assertEqual(catalog.flow_target, run_maestro.ROOT_DIR / ".maestro/real_flows")
        self.assertEqual(
            catalog.diagnostics_dir,
            run_maestro.ROOT_DIR / "build/maestro-real-jellyfin/diagnostics",
        )
        self.assertTrue(catalog.uninstall_before_install)
        self.assertEqual(media.flow_target, run_maestro.ROOT_DIR / ".maestro/media_flows")
        self.assertEqual(media.maestro_config, run_maestro.ROOT_DIR / ".maestro/media-config.yaml")
        self.assertTrue(media.use_adb_reverse)
        self.assertTrue(media.uninstall_before_install)

    def test_cli_options_override_compatible_environment_values(self) -> None:
        config = run_maestro.parse_config(
            [
                "media",
                "--no-adb-reverse",
                "--flow",
                "custom/flow.yaml",
                "--device",
                "cli-device",
            ],
            {
                "MAESTRO_USE_ADB_REVERSE": "1",
                "MAESTRO_FLOW_TARGET": "environment/flow.yaml",
                "MAESTRO_DEVICE_ID": "environment-device",
                "MAESTRO_SKIP_BUILD": "true",
            },
        )

        self.assertFalse(config.use_adb_reverse)
        self.assertEqual(config.flow_target, run_maestro.ROOT_DIR / "custom/flow.yaml")
        self.assertEqual(config.device_id, "cli-device")
        self.assertTrue(config.skip_build)

    def test_invalid_environment_values_fail_early(self) -> None:
        with self.assertRaisesRegex(run_maestro.RunnerError, "MAESTRO_SKIP_BUILD"):
            run_maestro.parse_config([], {"MAESTRO_SKIP_BUILD": "sometimes"})
        with self.assertRaisesRegex(run_maestro.RunnerError, "MAESTRO_JELLYFIN_PORT"):
            run_maestro.parse_config([], {"MAESTRO_JELLYFIN_PORT": "invalid"})
        with self.assertRaisesRegex(run_maestro.RunnerError, "MAESTRO_JELLYFIN_BUILD_ATTEMPTS"):
            run_maestro.parse_config([], {"MAESTRO_JELLYFIN_BUILD_ATTEMPTS": "0"})

    def test_offline_flow_requires_its_control_proxy_before_building(self) -> None:
        with self.assertRaisesRegex(run_maestro.RunnerError, "--fault offline"):
            run_maestro.parse_config(
                ["basic", "--flow", ".maestro/flows/09_download_offline_playback.yaml"], {}
            )


class CommandTests(unittest.TestCase):
    def test_tv_remote_regressions_are_qualified_only_in_the_tv_group(self) -> None:
        tv_remote_flows = {
            ".maestro/regression_flows/03_tv_library_focus.yaml",
            ".maestro/regression_flows/04_tv_player_keys.yaml",
            ".maestro/regression_flows/05_tv_next_episode_back.yaml",
            ".maestro/regression_flows/10_tv_settings_navigation.yaml",
        }

        android_15 = _registered_regression_flows(
            {"android-15": run_maestro_ci.GROUPS["android-15"]}
        )
        android_tv = _registered_regression_flows(
            {"android-tv-device": run_maestro_ci.GROUPS["android-tv-device"]}
        )

        self.assertTrue(tv_remote_flows.isdisjoint(android_15))
        self.assertSetEqual(android_tv, tv_remote_flows)

    def test_basic_routes_offline_only_flow_to_its_dedicated_ci_recipe(self) -> None:
        command = run_maestro.MaestroRunner(run_maestro.parse_config(["basic"], {})).maestro_command()
        self.assertIn("--exclude-tags", command)
        self.assertEqual(command[command.index("--exclude-tags") + 1], "fault-offline")
        flow = ROOT_DIR / ".maestro/flows/09_download_offline_playback.yaml"
        self.assertRegex(flow.read_text(), r"(?m)^  - fault-offline$")
        recipe = next(
            arguments for arguments in run_maestro_ci.GROUPS["android-15"]
            if str(flow.relative_to(ROOT_DIR)) in arguments
        )
        self.assertEqual(run_maestro.parse_config(recipe, {}).jellyfin_fault, "offline")

    def test_media_command_contains_resolved_preset_and_device_url(self) -> None:
        config = run_maestro.parse_config(["media", "--device", "emulator-5554"], {})
        command = run_maestro.MaestroRunner(config).maestro_command()

        self.assertEqual(
            command,
            [
                "maestro",
                "test",
                "-e",
                "JELLYFIN_URL=http://127.0.0.1:8096",
                "--device",
                "emulator-5554",
                "--config",
                str(run_maestro.ROOT_DIR / ".maestro/media-config.yaml"),
                "--test-output-dir",
                str(config.diagnostics_dir),
                str(run_maestro.ROOT_DIR / ".maestro/media_flows"),
            ],
        )

    def test_offline_fault_exposes_host_proxy_control_url(self) -> None:
        config = run_maestro.parse_config(["basic", "--fault", "offline", "--adb-reverse"], {})
        runner = run_maestro.MaestroRunner(config)
        runner.host_jellyfin_url = "http://127.0.0.1:8097"
        runner.device_service_port = 8097

        command = runner.maestro_command()

        self.assertIn("JELLYFIN_URL=http://127.0.0.1:8097", command)
        self.assertIn("JELLYFIN_CONTROL_URL=http://127.0.0.1:8097", command)
        self.assertNotIn("--exclude-tags", command)

    def test_tv_navigation_environment_is_forwarded_to_maestro_flows(self) -> None:
        config = run_maestro.parse_config(["basic"], {})
        with patch.dict(run_maestro.os.environ, {"MAESTRO_TV_REMOTE_NAV": "true"}):
            command = run_maestro.MaestroRunner(config).maestro_command()

        flag = command.index("MAESTRO_TV_REMOTE_NAV=true")
        self.assertEqual(command[flag - 1], "-e")

    def test_flutter_build_enables_stable_physical_device_controls(self) -> None:
        self.assertEqual(
            run_maestro.flutter_build_command(),
            (
                "flutter",
                "build",
                "apk",
                "--debug",
                "--dart-define=PLEZY_MAESTRO_E2E=true",
            ),
        )


    def test_explicit_device_url_wins_over_network_mode(self) -> None:
        config = run_maestro.parse_config(
            ["basic", "--adb-reverse", "--jellyfin-url", "http://device.test:9000"],
            {},
        )

        command = run_maestro.MaestroRunner(config).maestro_command()

        self.assertIn("JELLYFIN_URL=http://device.test:9000", command)


class LifecycleTests(unittest.TestCase):
    def test_fixture_container_names_are_unique_and_docker_errors_are_reported(self) -> None:
        config = run_maestro.parse_config([], {})
        runners = [run_maestro.MaestroRunner(config), run_maestro.MaestroRunner(config)]
        starts = [
            subprocess.CompletedProcess(["docker", "run"], 0, stdout="fixture-one\n"),
            subprocess.CompletedProcess(["docker", "run"], 0, stdout="fixture-two\n"),
        ]

        with patch.object(run_maestro, "_run_checked", side_effect=starts) as start:
            for runner in runners:
                runner._start_jellyfin()

        names = [
            call.args[0][call.args[0].index("--name") + 1]
            for call in start.call_args_list
        ]
        self.assertNotEqual(names[0], names[1])
        prefix = f"plezy-maestro-jellyfin-{config.jellyfin_port}-"
        self.assertTrue(all(name.startswith(prefix) for name in names))

        failure = subprocess.CalledProcessError(
            125,
            ["docker", "run"],
            stderr="Docker container name is already in use",
        )
        with patch.object(run_maestro, "_run_checked", side_effect=failure):
            with self.assertRaisesRegex(run_maestro.RunnerError, "already in use"):
                runners[0]._start_jellyfin()

    def test_runner_failure_collects_diagnostics_and_cleans_up(self) -> None:
        config = run_maestro.parse_config([], {})
        with patch.object(run_maestro, "MaestroRunner") as runner_type:
            runner = runner_type.return_value
            runner.run.side_effect = run_maestro.RunnerError("failed")
            with redirect_stderr(io.StringIO()):
                exit_status = run_maestro.run(config)

        self.assertEqual(exit_status, 1)
        runner.collect_failure_diagnostics.assert_called_once_with(1)
        runner.cleanup.assert_called_once_with()

    def test_opted_in_android_failure_collects_last_anr_and_trace_files(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            config = replace(
                run_maestro.parse_config(["--device", "emulator-5566"], {}),
                diagnostics_dir=Path(temporary),
            )
            runner = run_maestro.MaestroRunner(config)
            with (
                patch.dict(run_maestro.os.environ, {"MAESTRO_CAPTURE_ANR_TRACE": "true"}),
                patch.object(runner, "_write_command_output") as write_output,
                patch.object(
                    run_maestro.subprocess,
                    "run",
                    return_value=subprocess.CompletedProcess(
                        ["adb", "root"], 0, stdout="restarting adbd as root\n", stderr=""
                    ),
                ) as run_command,
                patch.object(runner, "_adb_run") as adb_run,
                patch.object(run_maestro, "safe_urlopen", side_effect=OSError("offline")),
                patch.object(run_maestro.shutil, "which", return_value=None),
            ):
                runner.collect_failure_diagnostics(1)

        commands = [call.args[0] for call in write_output.call_args_list]
        self.assertIn(("adb", "-s", "emulator-5566", "shell", "dumpsys", "activity", "lastanr"), commands)
        self.assertIn(
            ("adb", "-s", "emulator-5566", "shell", "dumpsys", "activity", "exit-info", run_maestro.APP_ID),
            commands,
        )
        self.assertIn(
            (
                "adb",
                "-s",
                "emulator-5566",
                "pull",
                "/data/anr",
                f"{temporary}/device-anr",
            ),
            commands,
        )
        self.assertEqual(run_command.call_args.args[0], ("adb", "-s", "emulator-5566", "root"))
        adb_run.assert_called_once_with("wait-for-device", check=False, timeout=60)

    def test_image_build_retries_once(self) -> None:
        config = replace(run_maestro.parse_config(["build-image"], {}), jellyfin_build_attempts=2)
        failure = subprocess.CalledProcessError(1, ["docker", "build"])
        success = subprocess.CompletedProcess(["docker", "build"], 0)

        with (
            patch.object(run_maestro, "_require_commands"),
            patch.object(run_maestro, "_run_checked", side_effect=[failure, success]) as run_command,
            patch.object(run_maestro.time, "sleep") as sleep,
            redirect_stderr(io.StringIO()),
        ):
            run_maestro.build_jellyfin_image(config)

        self.assertEqual(run_command.call_count, 2)
        command = run_command.call_args.args[0]
        refresh = command[command.index("--build-arg") + 1]
        self.assertRegex(refresh, r"^SECURITY_PACKAGE_REFRESH=\d{4}-\d{2}-\d{2}$")
        sleep.assert_called_once_with(5)

    def test_health_wait_rejects_degraded_until_healthy(self) -> None:
        runner = run_maestro.MaestroRunner(run_maestro.parse_config([], {}))
        degraded = MagicMock()
        degraded.__enter__.return_value.read.return_value = b"Degraded"
        healthy = MagicMock()
        healthy.__enter__.return_value.read.return_value = b" Healthy\n"

        with (
            patch.object(run_maestro.safe_http, "_open_http_request", side_effect=[degraded, healthy]),
            patch.object(run_maestro.time, "sleep") as sleep,
        ):
            runner._wait_for_health("http://jellyfin.test", attempts=2, interval=0.25, service="Jellyfin")

        sleep.assert_called_once_with(0.25)


class CiGroupTests(unittest.TestCase):
    def test_android_9_group_covers_core_catalog_media_and_recovery_flows(self) -> None:
        recipes = run_maestro_ci.GROUPS["android-9"]

        self.assertEqual(recipes[0], ("basic", "--adb-reverse"))
        self.assertEqual(recipes[1], ("catalog", "--adb-reverse"))
        self.assertEqual(recipes[2], ("media",))
        self.assertTrue(
            all("--adb-reverse" in recipe for recipe in recipes if recipe[0] == "basic")
        )
        registered_flows = _registered_regression_flows({"android-9": recipes})
        self.assertSetEqual(
            registered_flows,
            {
                ".maestro/regression_flows/06_playback_recovery.yaml",
                ".maestro/regression_flows/07_sheet_back_dismiss.yaml",
                ".maestro/regression_flows/08_track_choice_survives_pending_pass.yaml",
                ".maestro/regression_flows/09_language_picker_locales.yaml",
            },
        )
        self.assertTrue(
            any(".maestro/real_flows/02_music_browse.yaml" in recipe for recipe in recipes)
        )
        self.assertTrue(
            any(".maestro/flows/09_download_offline_playback.yaml" in recipe for recipe in recipes)
        )

    def test_android_15_group_can_stop_after_first_failed_suite(self) -> None:
        expected_runs = len(run_maestro_ci.GROUPS["android-15"])
        statuses = [0, 1, *([0] * (expected_runs - 2))]

        with (
            patch.object(run_maestro_ci.run_maestro, "main", side_effect=statuses) as run,
            redirect_stdout(io.StringIO()),
        ):
            exit_status = run_maestro_ci.run_group("android-15", fail_fast=True)

        self.assertEqual(exit_status, 1)
        self.assertEqual(run.call_count, 2)

    def test_android_15_group_continues_after_failure_without_fail_fast(self) -> None:
        expected_runs = len(run_maestro_ci.GROUPS["android-15"])
        statuses = [0, 1, *([0] * (expected_runs - 2))]

        with (
            patch.object(run_maestro_ci.run_maestro, "main", side_effect=statuses) as run,
            redirect_stdout(io.StringIO()),
        ):
            exit_status = run_maestro_ci.run_group("android-15")

        self.assertEqual(exit_status, 1)
        self.assertEqual(run.call_count, expected_runs)

    def test_android_15_instrumentation_has_an_isolated_target(self) -> None:
        with (
            patch.object(run_maestro_ci, "run_android_15_instrumentation") as instrumentation,
            redirect_stdout(io.StringIO()),
        ):
            exit_status = run_maestro_ci.run_target(run_maestro_ci.ANDROID_15_INSTRUMENTATION_TARGET)

        self.assertEqual(exit_status, 0)
        instrumentation.assert_called_once_with()

    def test_all_automatic_and_manual_recipes_are_valid_runner_invocations(
        self,
    ) -> None:
        target_sets = (
            ("automatic", run_maestro_ci.GROUPS),
            ("destructive-manual", run_maestro_ci.DESTRUCTIVE_MANUAL_TARGETS),
        )
        for classification, targets in target_sets:
            for target, recipes in targets.items():
                for arguments in recipes:
                    with self.subTest(
                        classification=classification,
                        target=target,
                        arguments=arguments,
                    ):
                        run_maestro.parse_config(arguments, {})

    def test_top_level_regression_flow_inventory_is_complete(self) -> None:
        inventory = {
            path.relative_to(ROOT_DIR).as_posix()
            for path in REGRESSION_FLOWS_DIR.glob("*.yaml")
        }
        automatic = _registered_regression_flows(run_maestro_ci.GROUPS)
        destructive_manual = _registered_regression_flows(
            run_maestro_ci.DESTRUCTIVE_MANUAL_TARGETS
        )

        self.assertFalse(automatic & destructive_manual)
        self.assertSetEqual(automatic | destructive_manual, inventory)

    def test_profile_regressions_are_only_in_the_destructive_manual_target(self) -> None:
        profile_flows = {
            ".maestro/regression_flows/01_profile_switch_isolation.yaml",
            ".maestro/regression_flows/02_profile_teardown.yaml",
        }
        manual_profile_flows = _registered_regression_flows(
            {
                "profile-regressions": run_maestro_ci.DESTRUCTIVE_MANUAL_TARGETS[
                    "profile-regressions"
                ]
            }
        )

        self.assertSetEqual(manual_profile_flows, profile_flows)
        self.assertTrue(
            profile_flows.isdisjoint(
                _registered_regression_flows(run_maestro_ci.GROUPS)
            )
        )

    def test_destructive_manual_recipes_have_distinct_diagnostics(self) -> None:
        for target, recipes in run_maestro_ci.DESTRUCTIVE_MANUAL_TARGETS.items():
            with self.subTest(target=target):
                configs = [
                    run_maestro.parse_config(arguments, {}) for arguments in recipes
                ]
                self.assertEqual(
                    len({config.jellyfin_log for config in configs}), len(configs)
                )
                self.assertEqual(
                    len({config.diagnostics_dir for config in configs}), len(configs)
                )

    def test_destructive_manual_target_requires_disposable_emulator_opt_in(
        self,
    ) -> None:
        with (
            patch.object(run_maestro_ci.run_maestro, "main") as run,
            redirect_stderr(io.StringIO()) as error_output,
        ):
            exit_status = run_maestro_ci.main(["profile-regressions"])

        self.assertEqual(exit_status, 2)
        run.assert_not_called()
        self.assertIn("Refusing destructive manual target", error_output.getvalue())
        self.assertIn("--disposable-emulator", error_output.getvalue())

    def test_destructive_manual_target_runs_after_explicit_opt_in(self) -> None:
        recipes = run_maestro_ci.DESTRUCTIVE_MANUAL_TARGETS["profile-regressions"]
        with (
            patch.object(run_maestro_ci.run_maestro, "main", return_value=0) as run,
            redirect_stdout(io.StringIO()),
        ):
            exit_status = run_maestro_ci.main(
                ["profile-regressions", "--disposable-emulator"]
            )

        self.assertEqual(exit_status, 0)
        self.assertEqual(
            [invocation.args[0] for invocation in run.call_args_list], list(recipes)
        )

    def test_ios_and_ipad_run_complete_flow_suites_with_slow_simulator_startup(self) -> None:
        workflow = (ROOT_DIR / ".github/workflows/ios-interactive-qa.yml").read_text()
        for label in (
            "Run the complete iPhone Maestro flow suite",
            "Run the complete iPad Maestro flow suite",
        ):
            start = workflow.index(f"- name: {label}")
            end = workflow.index(".maestro/flows", start)
            flow_step = workflow[start:end]
            self.assertIn("timeout-minutes: 75", flow_step)
            self.assertIn('MAESTRO_DRIVER_STARTUP_TIMEOUT: "300000"', flow_step)
            self.assertIn("JELLYFIN_URL=http://127.0.0.1:8096", flow_step)

    def test_group_stops_after_interruption(self) -> None:
        with (
            patch.object(run_maestro_ci.run_maestro, "main", return_value=143) as run,
            redirect_stdout(io.StringIO()),
        ):
            exit_status = run_maestro_ci.run_group("android-15")

        self.assertEqual(exit_status, 143)
        run.assert_called_once_with(("basic",))


if __name__ == "__main__":
    unittest.main()
