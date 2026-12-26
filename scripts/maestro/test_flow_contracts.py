from pathlib import Path
import re
import unittest


ROOT = Path(__file__).resolve().parents[2]


class MaestroFlowContractTests(unittest.TestCase):
    def test_real_music_browse_handles_tv_and_compact_library_options(self) -> None:
        flow = (ROOT / ".maestro/real_flows/02_music_browse.yaml").read_text()

        mobile_start = flow.index('true: ${!output.useTvRemoteNavigation}')
        mobile_flow = flow[mobile_start:]
        library_entry = mobile_flow.index('- tapOn: "(?s)^Libraries.*"')
        album_check = mobile_flow.index('visible: "(?s)^Regression Album.*"')
        self.assertLess(library_entry, album_check)
        self.assertIn('TV_REMOTE_NAV: ${MAESTRO_TV_REMOTE_NAV || "false"}', flow)
        tv_start = flow.index('true: ${output.useTvRemoteNavigation}')
        tv_end = flow.index('true: ${!output.useTvRemoteNavigation}', tv_start)
        tv_flow = flow[tv_start:tv_end]
        self.assertEqual(tv_flow.count('pressKey: "Remote Dpad Down"'), 3)
        tv_route = (
            'tapOn: "(?s)^More.*"',
            'tapOn: "(?s)^Open the music library.*"',
            'tapOn: "Maestro Music"',
            'tapOn: "Browse"',
        )
        positions = [tv_flow.index(step) for step in tv_route]
        self.assertEqual(positions, sorted(positions))
        self.assertIn('visible: "(?s)^Open the music library.*"', tv_flow)
        self.assertEqual(
            flow.count(
                '    when:\n'
                '      visible: "Options"\n'
                '    commands:\n'
                '      - tapOn: "Options"\n'
                '- tapOn: "Library options"'
            ),
            3,
        )

    def test_real_media_catalog_uses_the_tv_remote_for_the_collapsed_search_rail(self) -> None:
        flow = (ROOT / ".maestro/real_flows/01_media_catalog.yaml").read_text()
        self.assertIn('TV_REMOTE_NAV: ${MAESTRO_TV_REMOTE_NAV || "false"}', flow)
        self.assertIn('file: ../subflows/onboard_jellyfin_tv_device.yaml', flow)
        self.assertIn('text: "(?s)^Search.*"', flow)
        self.assertIn('focused: true', flow)
        self.assertIn('pressKey: "Remote Dpad Center"', flow)
        self.assertLess(
            flow.index('pressKey: "Remote Dpad Center"'),
            flow.index('visible: "Search movies, shows, music..."'),
        )

    def test_profile_and_settings_flows_use_the_current_menu_accessibility_labels(self) -> None:
        paths = (
            ".maestro/flows/07_profiles_settings.yaml",
            ".maestro/subflows/open_settings.yaml",
            ".maestro/subflows/onboard_jellyfin_tv.yaml",
            ".maestro/subflows/create_guest_jellyfin_profile.yaml",
            ".maestro/regression_flows/01_profile_switch_isolation.yaml",
        )

        for relative_path in paths:
            flow = (ROOT / relative_path).read_text()
            with self.subTest(flow=relative_path):
                self.assertIn('text: "(?s)^(?:Manage profiles|Profiles)$"', flow)
                selector = r'(?s)^(?:[A-Z]|Profiles|Discover\\nProfiles)$'
                self.assertIn(selector, flow)
                self.assertNotIn('text: "Manage profiles"', flow)
                self.assertNotIn('text: "Profiles"', flow)
        matcher = r'(?s)^(?:[A-Z]|Profiles|Discover\nProfiles)$'
        for label in ("M", "E", "Profiles", "Discover\nProfiles"):
            with self.subTest(label=label):
                self.assertIsNotNone(re.fullmatch(matcher, label))
        for relative_path in (
            ".maestro/flows/07_profiles_settings.yaml",
            ".maestro/subflows/open_settings.yaml",
            ".maestro/subflows/onboard_jellyfin_tv.yaml",
        ):
            flow = (ROOT / relative_path).read_text()
            with self.subTest(settings_flow=relative_path):
                self.assertIn('text: "(?s).*Settings$"', flow)

    def test_profile_creation_accepts_current_name_field_hints(self) -> None:
        selector = '"(?s).*?(?:e.g. Guests, Kids, Family Room|Who is this profile for[?]).*"'
        for relative_path in (
            ".maestro/flows/07_profiles_settings.yaml",
            ".maestro/subflows/create_guest_jellyfin_profile.yaml",
        ):
            flow = (ROOT / relative_path).read_text()
            with self.subTest(flow=relative_path):
                self.assertIn(f"- tapOn: {selector}", flow)

    def test_profile_creation_handles_tv_name_dialog_and_phone_wizard(self) -> None:
        flow = (ROOT / ".maestro/flows/07_profiles_settings.yaml").read_text()
        name_flow = (ROOT / ".maestro/subflows/enter_e2e_guest_profile_name.yaml").read_text()
        tv_submit_flow = (ROOT / ".maestro/subflows/submit_e2e_guest_profile_tv.yaml").read_text()
        create_submit_flow = (ROOT / ".maestro/subflows/submit_e2e_guest_profile_create.yaml").read_text()
        continue_submit_flow = (ROOT / ".maestro/subflows/submit_e2e_guest_profile_continue.yaml").read_text()

        self.assertNotIn("      - hideKeyboard", flow)
        self.assertIn('TV_REMOTE_NAV: ${MAESTRO_TV_REMOTE_NAV || "false"}', flow)
        self.assertIn('evalScript: ${output.useTvRemoteNavigation = TV_REMOTE_NAV === "true"}', flow)
        self.assertIn("TV_REMOTE_NAV: ${TV_REMOTE_NAV}", flow)
        self.assertIn('TV_REMOTE_NAV: ${TV_REMOTE_NAV || "false"}', name_flow)
        self.assertIn('evalScript: ${output.useTvRemoteNavigation = TV_REMOTE_NAV === "true"}', name_flow)
        self.assertIn("../subflows/submit_e2e_guest_profile_tv.yaml", flow)
        self.assertIn("../subflows/submit_e2e_guest_profile_create.yaml", flow)
        self.assertIn("../subflows/submit_e2e_guest_profile_continue.yaml", flow)
        self.assertIn('tapOn: "Create profile"', create_submit_flow)
        self.assertIn('tapOn: "Continue"', continue_submit_flow)
        self.assertIn('tapOn: "(?s)^Create profile.*$"', tv_submit_flow)
        self.assertNotIn('visible: "Save"', flow)
        self.assertNotIn('notVisible: "Save"', flow)
        self.assertIn('assertVisible: "(?s)^Save(?:\\\\nSave)?$"', flow)
        self.assertIn('platform: iOS\n    commands:\n      - tapOn: "Continue"', flow)

    def test_guest_profile_name_subflow_declares_a_maestro_app(self) -> None:
        flow = (ROOT / ".maestro/subflows/enter_e2e_guest_profile_name.yaml").read_text()

        self.assertIn("appId: org.snapetech.pleazyng", flow)

    def test_every_codec_fixture_is_extended_for_interactive_track_switches(self) -> None:
        dockerfile = (ROOT / ".maestro/jellyfin-demo/Dockerfile").read_text()
        prepare_media = dockerfile.split("python3 prepare_maestro_media.py", 1)[1].split(
            "&& python3 maestro_real_jellyfin.py prepare", 1
        )[0]

        self.assertIn('--duration "${PLEZY_DEMO_MEDIA_DURATION}"', prepare_media)
        self.assertNotRegex(prepare_media, r"(?m)^\s*--extend(?:\s|$)")

    def test_existing_sessions_get_a_bounded_slow_emulator_startup_window(self) -> None:
        flow = (ROOT / ".maestro/subflows/ensure_onboarded.yaml").read_text()

        self.assertEqual(flow.count("timeout: 60000"), 2)

    def test_onboarding_uses_sign_in_controls_or_server_backed_home_markers(self) -> None:
        flow = (ROOT / ".maestro/subflows/ensure_onboarded.yaml").read_text()
        onboarding = (ROOT / ".maestro/subflows/onboard_jellyfin.yaml").read_text()

        self.assertIn(
            'visible: "(?s)^(?:Sign in with Plex|Connect to Jellyfin|Wait).*"',
            flow,
        )
        self.assertEqual(flow.count('visible: "(?s)^(?:Recently Added.*|Continue Watching)$"'), 1)
        self.assertIn("Continue Watching", flow)
        self.assertIn('visible: "(?s)^Recently Added.*$"', onboarding)
        self.assertNotIn("Discover|Home", flow)
        self.assertNotIn("Discover|Home|Recently Added", onboarding)

    def test_tv_home_onboarding_reveals_the_focused_hero_before_checking_catalog(self) -> None:
        flow = (ROOT / ".maestro/flows/02_onboarding_home.yaml").read_text()

        self.assertRegex(flow, r'(?m)^- pressKey: "Remote Dpad Right"$')
        self.assertNotIn('visible:\n        id: "tv_browse_rail_selection"', flow)
        self.assertLess(flow.index('pressKey: "Remote Dpad Right"'), flow.index("Alpha Archive"))
        self.assertIn('notVisible: "Libraries"', flow)
        self.assertLess(flow.index('pressKey: "Remote Dpad Left"'), flow.index('assertVisible: "(?s)^Libraries.*"'))

    def test_library_browse_waits_for_tv_focus_before_selecting_the_device_form(self) -> None:
        flow = (ROOT / ".maestro/flows/03_library_browse.yaml").read_text()
        fire_tv_workflow = (ROOT / ".github/workflows/android-firetv-interactive-qa.yml").read_text()

        flag = flow.index('TV_REMOTE_NAV: ${MAESTRO_TV_REMOTE_NAV || "false"}')
        tv_onboarding = flow.index("file: ../subflows/onboard_jellyfin_tv_device.yaml")
        tv_branch = flow.index('true: ${output.useTvRemoteNavigation}', tv_onboarding)
        recommended = flow.index('visible: "Recommended"', tv_branch)
        loaded_row = flow.index('visible: "Recently added in maestro"', recommended)
        loaded_item = flow.index('visible: "(?s).*Zulu Zone 4.*"', loaded_row)
        recommended_focus = flow.index('text: "(?s)^Recommended.*"\n          focused: true', recommended)
        browse_focus = flow.index('text: "(?s)^Browse.*"\n          focused: true', recommended)
        enter_grid = flow.index('pressKey: "Remote Dpad Center"', browse_focus)
        mobile_branch = flow.index('true: ${!output.useTvRemoteNavigation}', recommended)
        touch_libraries = flow.index('- tapOn: "(?s)^Libraries.*"', mobile_branch)
        touch_browse = flow.index('- tapOn: "Browse"', touch_libraries)
        first_title = flow.index('extendedWaitUntil:\n    visible: "(?s).*Alpha Archive.*"', enter_grid)
        details_tap = flow.index('- tapOn: "(?s).*Alpha Archive.*"', first_title)
        details_synopsis = flow.index('assertVisible: "A deterministic title for TV alphabet focus coverage."', details_tap)
        details_play = flow.index('assertVisible: "(?s).*Play.*"', details_tap)
        tv_focus = (ROOT / ".maestro/regression_flows/03_tv_library_focus.yaml").read_text()
        self.assertIn('visible: "(?s).*Play.*"', tv_focus)
        self.assertLess(flag, tv_onboarding)
        self.assertLess(tv_onboarding, recommended)
        self.assertLess(recommended, enter_grid)
        self.assertIn('pressKey: "Remote Dpad Left"', flow[tv_onboarding:recommended])
        self.assertIn('pressKey: "Remote Dpad Down"', flow[tv_onboarding:recommended])
        self.assertLess(recommended, recommended_focus)
        self.assertLess(recommended, loaded_row)
        self.assertLess(loaded_row, loaded_item)
        self.assertLess(loaded_item, recommended_focus)
        self.assertIn(
            'times: 4\n          while:\n            notVisible:\n              text: "(?s)^Recommended.*"\n              focused: true',
            flow[loaded_item:recommended_focus],
        )
        self.assertLess(recommended_focus, browse_focus)
        self.assertIn('pressKey: "Remote Dpad Up"', flow[recommended:recommended_focus])
        self.assertIn('pressKey: "Remote Dpad Right"', flow[recommended_focus:browse_focus])
        self.assertLess(recommended, browse_focus)
        self.assertLess(browse_focus, enter_grid)
        self.assertLess(enter_grid, mobile_branch)
        self.assertLess(mobile_branch, touch_libraries)
        self.assertLess(touch_libraries, touch_browse)
        self.assertLess(enter_grid, first_title)
        self.assertLess(touch_browse, first_title)
        self.assertLess(details_tap, details_synopsis)
        self.assertLess(details_synopsis, details_play)
        self.assertNotIn('visible: "Overview"', flow)
        self.assertNotIn("Maestro Movies", flow)
        self.assertIn('assertVisible: "(?s).*Alpha Archive.*"', flow)
        self.assertIn('MAESTRO_TV_REMOTE_NAV: "true"', fire_tv_workflow)

    def test_android_auth_back_selector_targets_the_toolbar(self) -> None:
        flow = (ROOT / ".maestro/flows/01_auth.yaml").read_text()
        self.assertIn('visible: "(?s)^Server URLs.*"', flow)
        self.assertIn('text: "Back"\n          leftOf: "Add Jellyfin server"\n          above: "Find server"', flow)
        self.assertIn('visible: "(?s)^Server address.*"', flow)
        self.assertIn('assertVisible: "(?s)^User name.*"', flow)
        self.assertIn('assertVisible: "(?s)^Password.*"', flow)
        self.assertIn('      - back\n- waitForAnimationToEnd:', flow)

    def test_android_back_flow_covers_legacy_and_tv_server_forms(self) -> None:
        flow = (ROOT / ".maestro/flows/10_android_back.yaml").read_text()
        self.assertIn('visible: "(?s)^Server URLs.*"', flow)
        self.assertIn('inputText: "http://127.0.0.1"', flow)
        self.assertIn('visible: "(?s)^Server address.*"', flow)
        self.assertIn('assertVisible: "(?s)^User name.*"', flow)
        self.assertIn('visible: "(?s)^(?:Sign in with Plex|Plex).*"', flow)

    def test_downloads_empty_state_matches_tree_empty_copy(self) -> None:
        flow = (ROOT / ".maestro/flows/06_downloads.yaml").read_text()

        self.assertIn('visible: "(?s)^(?:Nothing is downloading.*|No downloads.*)$"', flow)

    def test_profile_flows_match_legacy_and_tv_picker_copy(self) -> None:
        paths = (
            ".maestro/flows/07_profiles_settings.yaml",
            ".maestro/subflows/create_guest_jellyfin_profile.yaml",
            ".maestro/regression_flows/01_profile_switch_isolation.yaml",
            ".maestro/regression_flows/02_profile_teardown.yaml",
        )
        for relative_path in paths:
            flow = (ROOT / relative_path).read_text()
            with self.subTest(flow=relative_path):
                self.assertIn('Who’s watching[?]', flow)
                self.assertIn('Switch Profile', flow)

    def test_profile_picker_has_accessible_name_and_tv_submit_uses_remote_focus(self) -> None:
        screen = (ROOT / "lib/screens/discover_screen.dart").read_text()
        flow = (ROOT / ".maestro/subflows/submit_e2e_guest_profile_tv.yaml").read_text()

        self.assertIn("label: t.profiles.sectionTitle", screen)
        self.assertIn("button: true", screen)
        self.assertIn('tapOn: "(?s)^Create profile.*$"', flow)
        self.assertNotIn('tapOn: "Create profile"', flow)

    def test_settings_flow_activates_the_new_profile_before_profile_scoped_checks(self) -> None:
        flow = (ROOT / ".maestro/flows/07_profiles_settings.yaml").read_text()

        picker_assertion = flow.index('assertVisible: "(?is).*E2E Guest.*"')
        activate_profile = flow.index('- tapOn: "(?is).*E2E Guest.*"', picker_assertion)
        settings = flow.index('text: "(?s).*Settings$"', activate_profile)

        self.assertLess(picker_assertion, activate_profile)
        self.assertLess(activate_profile, settings)

    def test_android_interactive_workflows_stop_after_a_failed_maestro_suite(self) -> None:
        workflow_paths = (
            ".github/workflows/foldable-android.yml",
            ".github/workflows/android-firetv-interactive-qa.yml",
            ".github/workflows/android-legacy-interactive-qa.yml",
            ".github/workflows/android-universal-tablet-interactive-qa.yml",
        )
        for relative_path in workflow_paths:
            workflow = (ROOT / relative_path).read_text().replace("\\\n", " ")
            commands = [
                line.strip()
                for line in workflow.splitlines()
                if "python3 scripts/maestro/run_maestro_ci.py" in line
            ]
            with self.subTest(workflow=relative_path):
                self.assertTrue(commands)
                for command in commands:
                    self.assertIn("--fail-fast", command)

    def test_fire_tv_failure_artifact_keeps_fixture_server_logs(self) -> None:
        workflow = (ROOT / ".github/workflows/android-firetv-interactive-qa.yml").read_text()
        artifact_step = workflow.split("- name: Preserve Fire TV interaction evidence", 1)[1]

        self.assertIn("${{ runner.temp }}/firetv-maestro/", artifact_step)
        self.assertIn("build/maestro/", artifact_step)

    def test_fire_tv_runs_shared_coverage_with_tv_navigation(self) -> None:
        workflow = (ROOT / ".github/workflows/android-firetv-interactive-qa.yml").read_text()
        tv_navigation = workflow.index("export MAESTRO_TV_REMOTE_NAV=true")
        android = workflow.index("run_maestro_ci.py android-15 --fail-fast")
        tv = workflow.index("run_maestro_ci.py android-tv-device --fail-fast")

        self.assertLess(tv_navigation, android)
        self.assertLess(android, tv)
        self.assertNotIn("export MAESTRO_TV_REMOTE_NAV=false", workflow)

    def test_arm64_tablet_qemu_preview_exports_its_plugin_directory(self) -> None:
        workflow = (ROOT / ".github/workflows/android-tablet-interactive-qa.yml").read_text()
        qemu_setup = workflow.split("- name: Install QEMU 11 preview for ARM64 tablet emulation", 1)[1].split(
            "- name: Install and interact with the tablet builds", 1
        )[0]
        plugin_directory = 'export ANDROID_EMULATOR_LIBRARY_DIR="$preview_sdk/emulators/latest/lib/qemu"'

        self.assertIn(plugin_directory, qemu_setup)
        self.assertLess(qemu_setup.index(plugin_directory), qemu_setup.index('"$qemu" --version'))
        self.assertIn('test -d "$ANDROID_EMULATOR_LIBRARY_DIR"', qemu_setup)
        self.assertIn("ANDROID_EMULATOR_LIBRARY_DIR=%s\\n", qemu_setup)

    def test_android_player_back_exits_after_hiding_controls_if_needed(self) -> None:
        flow = (ROOT / ".maestro/flows/05_playback.yaml").read_text()
        pause = flow.index('visible: "Pause"')
        android_branch = flow.index("platform: Android", pause)
        mobile_branch = flow.index('true: ${!output.useTvRemoteNavigation}', android_branch)
        first_back = flow.index('pressKey: "back"', mobile_branch)
        fallback = flow.index('notVisible: "Overview"', first_back)
        second_back = flow.index('pressKey: "back"', fallback)
        overview = flow.index('visible: "Overview"', second_back)

        self.assertLess(pause, first_back)
        self.assertLess(first_back, fallback)
        self.assertLess(fallback, second_back)
        self.assertLess(second_back, overview)

    def test_ipad_waits_for_form_before_optional_keyboard_dismissal(self) -> None:
        flow = (ROOT / ".maestro/ios/01_auth_ipad.yaml").read_text()
        connect = flow.index('- tapOn: "Connect to Jellyfin"')
        form_wait = flow.index('visible: "Add Jellyfin server"', connect)
        hide_keyboard = flow.index('text: "Hide keyboard"', form_wait)

        self.assertLess(connect, form_wait)
        self.assertLess(form_wait, hide_keyboard)
        self.assertIn("optional: true", flow[hide_keyboard : hide_keyboard + 80])
        self.assertNotIn("- hideKeyboard", flow)
        self.assertNotIn("- retry:", flow)

    def test_tv_alphabet_focus_steps_land_on_m_then_z(self) -> None:
        flow = (ROOT / ".maestro/regression_flows/03_tv_library_focus.yaml").read_text()

        first_alpha = flow.index('visible: "(?s).*Alpha Archive.*"')
        detail = flow.index('visible: "Title"', first_alpha)
        returned_alpha = flow.index('visible: "(?s).*Alpha Archive.*"', detail)
        self.assertLess(first_alpha, detail)
        self.assertLess(detail, returned_alpha)

        right = re.search(
            r'- repeat:\n\s+times: (\d+)\n\s+while:\n\s+notVisible:\n'
            r'\s+text: "A"\n\s+focused: true\n\s+commands:\n'
            r'\s+- pressKey: "Remote Dpad Right"',
            flow,
        )
        down_steps = re.findall(
            r'- repeat:\n\s+times: (\d+)\n\s+commands:\n\s+- pressKey: "Remote Dpad Down"', flow
        )
        self.assertIsNotNone(right)
        self.assertEqual(right.group(1), "24")  # Bound the viewport-independent search.
        self.assertLess(returned_alpha, right.start())
        focus_a = flow.index('text: "A"\n      focused: true', right.end())
        self.assertLess(right.end(), focus_a)
        self.assertEqual(down_steps[:2], ["12", "13"])  # A→M, then M→Z.
        focus_m = flow.index('text: "M"\n      focused: true', focus_a)
        focus_z = flow.index('text: "Z"\n      focused: true', focus_m)
        self.assertIn('visible: "(?s).*Mike Matrix.*"', flow)
        self.assertIn('visible: "(?s).*Zulu Zone.*"', flow)
        self.assertLess(focus_a, focus_m)
        self.assertLess(focus_m, focus_z)
        self.assertIn('- pressKey: "Remote Dpad Left"', flow)

        zulu = flow.index('visible: "(?s).*Zulu Zone.*"')
        returned_to_grid = flow.index('- pressKey: "Remote Dpad Left"', zulu)
        browse_mode = flow.index('- assertVisible: "Select items"', returned_to_grid)
        activation = flow.index('- pressKey: "Remote Dpad Center"', browse_mode)
        detail = flow.index('visible: "Title"', activation)
        self.assertLess(returned_to_grid, browse_mode)
        self.assertLess(browse_mode, activation)
        self.assertLess(activation, detail)

    def test_logout_preserves_authenticated_session_and_returns_home_first(self) -> None:
        settings_flow = (ROOT / ".maestro/flows/07_profiles_settings.yaml").read_text()
        flow = (ROOT / ".maestro/flows/08_logout.yaml").read_text()

        settings_checks = "file: ../subflows/settings_deep_checks.yaml"
        return_home = (
            '- back\n- extendedWaitUntil:\n'
            '    visible: "(?s)^(?:Discover|Home.*|Recently Added.*)$"'
        )
        self.assertIn(settings_checks, settings_flow)
        self.assertIn(return_home, settings_flow)
        self.assertLess(settings_flow.index(settings_checks), settings_flow.index(return_home))
        profile_home = (
            '- extendedWaitUntil:\n'
            '    visible: "(?s)^(?:Recently Added.*|Continue Watching)$"\n'
            '    timeout: 10000'
        )
        self.assertIn(profile_home, settings_flow)
        self.assertIn("- launchApp\n", flow)
        self.assertIn('- tapOn: "Log out"', flow)
        self.assertNotIn('text: "Log out"\n    below:', flow)
        self.assertIn(
            'visible: "(?s)^(?:Sign in with Plex|Plex).*"\n    file: ../subflows/onboard_jellyfin.yaml',
            flow,
        )
        self.assertIn('visible: "(?s)^(?:Discover|Home.*|Recently Added.*)$"', flow)
        self.assertNotIn("- repeat:", flow)
        self.assertIn(
            'assertNotVisible: "(?s)^(?:Discover|Home.*|Recently Added.*)$"',
            flow,
        )

    def test_jellyfin_onboarding_submits_once_after_hiding_keyboard(self) -> None:
        flow = (ROOT / ".maestro/subflows/onboard_jellyfin.yaml").read_text()

        self.assertNotIn("pressKey: ENTER", flow)
        self.assertEqual(flow.count('tapOn: "Sign in"'), 1)
        self.assertLess(flow.index("- hideKeyboard"), flow.index('- tapOn: "Sign in"'))
        self.assertLess(flow.index('- tapOn: "Sign in"'), flow.index('visible: "Unencrypted connection"'))
        self.assertIn('visible: "(?s)^Server address.*"', flow)
        self.assertIn('file: finish_jellyfin_tv_server_form.yaml', flow)
        self.assertIn(
            'visible: "(?s)^Recently Added.*$"\n    timeout: 30000',
            flow,
        )

    def test_tv_jellyfin_server_form_uses_remote_keyboard_and_quick_connect_fallback(self) -> None:
        flow = (ROOT / ".maestro/subflows/finish_jellyfin_tv_server_form.yaml").read_text()

        self.assertIn('tapOn: "(?s)^Server address.*"', flow)
        self.assertIn('- inputText: ${JELLYFIN_URL}', flow)
        self.assertIn('assertVisible: "(?s)^Server address\\\\nServer address\\\\n${JELLYFIN_URL}$"', flow)
        self.assertNotIn('http://127.0.0.1:18096', flow)
        self.assertIn('tapOn: "Next field"', flow)
        self.assertIn('tapOn: "Done"', flow)
        self.assertIn('visible: "Waiting for you to approve this TV"', flow)
        self.assertIn('text: "(?s)^Use a password instead.*"', flow)
        self.assertEqual(flow.count('visible: "Unencrypted connection"'), 2)

    def test_codec_track_flow_checks_the_track_panel_not_the_chapter_sheet(self) -> None:
        flow = (ROOT / ".maestro/subflows/switch_codec_tracks.yaml").read_text()

        self.assertIn('- assertNotVisible: "Chapters and bookmarks"', flow)
        self.assertLess(flow.index('assertVisible: "${SUBTITLE_TRACK}"'), flow.index('text: "${AUDIO_TRACK}"'))

    def test_hevc_flac_audio_matcher_accepts_the_player_accessibility_label(self) -> None:
        flow = (ROOT / ".maestro/media_flows/06_hevc_flac.yaml").read_text()
        match = re.search(r'AUDIO_TRACK: "([^"]+)"', flow)
        self.assertIsNotNone(match)
        assert match is not None
        pattern = match.group(1).replace("\\\\", "\\")
        self.assertRegex(
            "Japanese · Japanese 5.1 FLAC · FLAC · 5.1, Audio & Subtitles",
            pattern,
        )

    def test_codec_track_matchers_accept_selected_audio_subtitles_labels(self) -> None:
        suffix = r"(?:,\s*Audio & Subtitles)?$"
        for flow_path in sorted((ROOT / ".maestro/media_flows").glob("*.yaml")):
            flow = flow_path.read_text()
            for key in ("AUDIO_TRACK", "SUBTITLE_TRACK", "SHEET_MARKER"):
                for raw_pattern in re.findall(rf'{key}: "([^"]+)"', flow):
                    with self.subTest(flow=flow_path.name, matcher=key):
                        pattern = raw_pattern.replace("\\\\", "\\")
                        self.assertIn(suffix, pattern)

        flow = (ROOT / ".maestro/media_flows/03_av1.yaml").read_text()
        for key, label in (
            (
                "AUDIO_TRACK",
                "English · English - Opus 2.0 · Opus · Stereo, Audio & Subtitles",
            ),
            (
                "SUBTITLE_TRACK",
                "English · Signs & Songs [REVO / niizk] · ASS, Audio & Subtitles",
            ),
        ):
            match = re.search(rf'{key}: "([^"]+)"', flow)
            self.assertIsNotNone(match)
            assert match is not None
            self.assertRegex(label, match.group(1).replace("\\\\", "\\"))

    def test_codec_track_flows_reopen_audio_panel_and_verify_selected_track(self) -> None:
        reveal = (ROOT / ".maestro/subflows/reveal_playback_controls.yaml").read_text()
        sheet_header = r"(?s)^Audio & Subtitles$"
        player_track_button = "Japanese · Japanese 5.1ch 24bit DTS-HD MA · DTS-HD MA · 5.1, Audio & Subtitles"
        self.assertRegex("Audio & Subtitles", sheet_header)
        self.assertNotRegex(player_track_button, sheet_header)
        self.assertIn('notVisible: "(?s)^.*Audio & Subtitles$"', reveal)
        self.assertIn('visible: "(?s)^(?:Show|Hide) playback controls$"', reveal)
        self.assertIn('visible: "Show playback controls"', reveal)
        self.assertIn('visible: "Hide playback controls"', reveal)
        self.assertIn('- pressKey: "tab"', reveal)
        self.assertNotIn('tapOn:\n                text: "Show playback controls"', reveal)
        self.assertNotIn("point: 50%, 50%", reveal)
        for relative_path in (
            ".maestro/subflows/switch_codec_tracks.yaml",
            ".maestro/subflows/switch_codec_tracks_deep.yaml",
        ):
            with self.subTest(flow=relative_path):
                flow = (ROOT / relative_path).read_text()
                self.assertEqual(flow.count("file: reveal_playback_controls.yaml"), 2)
                self.assertEqual(flow.count('notVisible: "(?s)^Audio & Subtitles$"'), 2)
                self.assertEqual(flow.count('visible: "(?s)^.*Audio & Subtitles$"'), 2)
                self.assertEqual(flow.count('- tapOn: "(?s)^.*Audio & Subtitles$"'), 2)
                if relative_path.endswith("switch_codec_tracks.yaml"):
                    self.assertEqual(flow.count('notVisible: "${SUBTITLE_TRACK}"\n    timeout: 30000'), 2)
                    self.assertIn('visible: "${SUBTITLE_TRACK}"', flow)
                    self.assertIn('notVisible: "${SUBTITLE_TRACK}"', flow)
                else:
                    self.assertEqual(flow.count('notVisible: "${SHEET_MARKER}"'), 2)
                    self.assertEqual(flow.count('visible: "${SHEET_MARKER}"'), 2)

    def test_playback_flow_reveals_controls_then_returns_to_media_detail(self) -> None:
        flow = (ROOT / ".maestro/flows/05_playback.yaml").read_text()
        demo_image = (ROOT / ".maestro/jellyfin-demo/Dockerfile").read_text()

        tap = 'point: "50%, 50%"'
        pause = 'visible: "Pause"'
        search = '- tapOn: "(?s)^Search.*"'
        movie = 'visible: "(?s).*Maestro Movie.*"'
        self.assertIn(search, flow)
        self.assertIn('inputText: "Maestro"', flow)
        self.assertIn(movie, flow)
        self.assertIn(f'- tapOn: "(?s).*Maestro Movie.*"', flow)
        self.assertLess(flow.index(search), flow.index(movie))
        self.assertNotIn('tapOn: "Browse"', flow)
        self.assertIn('--extend-file "/media/movies/maestro-movie/Maestro Movie.mp4"', demo_image)
        self.assertIn('notVisible: "Pause"', flow)
        self.assertLess(flow.index('notVisible: "Pause"'), flow.index(tap))
        self.assertLess(flow.index(tap), flow.index(pause))
        self.assertIn('text: "(?s)^(?:Play|Resume)$"', flow)
        back = flow.index("      - back")
        detail_visible = flow.index('visible: "Overview"', back)
        self.assertLess(back, detail_visible)
        self.assertIn("timeout: 10000", flow[detail_visible:detail_visible + 80])
        self.assertNotIn('notVisible: "Pause"', flow[back:])

    def test_tv_profile_settings_checks_tv_categories_without_mobile_deep_checks(self) -> None:
        flow = (ROOT / ".maestro/flows/07_profiles_settings.yaml").read_text()
        appearance = flow.index('visible: "(?s)^Appearance.*"')
        tv_start = flow.index('true: ${output.useTvRemoteNavigation}', appearance)
        tv_end = flow.index('- runFlow:', tv_start)
        tv_branch = flow[tv_start:tv_end]
        mobile_start = flow.index('true: ${!output.useTvRemoteNavigation}', tv_end)
        mobile_end = flow.index('- runFlow:', mobile_start)
        mobile_branch = flow[mobile_start:mobile_end]
        deep_checks = flow.index('file: ../subflows/settings_deep_checks.yaml')

        for category in ("Profiles and household", "Playback", "Servers and connections", "Services and accounts"):
            with self.subTest(category=category):
                self.assertIn(f'assertVisible: "(?s)^{category}.*"', tv_branch)
        self.assertIn('assertVisible: "(?s)^Video Playback.*"', mobile_branch)
        self.assertIn('true: ${!output.useTvRemoteNavigation}', flow[deep_checks - 120:deep_checks])

    def test_playback_flow_reveals_icon_only_tv_search_before_opening_search(self) -> None:
        flow = (ROOT / ".maestro/flows/05_playback.yaml").read_text()

        self.assertIn('TV_REMOTE_NAV: ${MAESTRO_TV_REMOTE_NAV || "false"}', flow)
        self.assertIn('evalScript: ${output.useTvRemoteNavigation = TV_REMOTE_NAV === "true"}', flow)
        tv_branch = flow[flow.index('true: ${output.useTvRemoteNavigation}'):]
        self.assertIn('times: 4\n          while:\n            notVisible: "Search"', tv_branch)
        self.assertIn('pressKey: "Remote Dpad Left"', tv_branch)
        self.assertIn('tapOn: "Search"', tv_branch)
        self.assertIn('visible: "Search everything"', tv_branch)
        self.assertIn('tapOn: "Search everything"', tv_branch)
        self.assertIn('inputText: "Maestro"', tv_branch)

    def test_tv_playback_activates_the_focused_play_button_with_remote_center(self) -> None:
        flow = (ROOT / ".maestro/flows/05_playback.yaml").read_text()
        play = flow.index('visible: "(?s)^Play.*"')
        pause = flow.index('visible: "Pause"', play)
        tv_play = flow[play:pause]

        self.assertIn('true: ${output.useTvRemoteNavigation}', tv_play)
        self.assertIn('pressKey: "Remote Dpad Center"', tv_play)
        self.assertIn('when:\n            visible: "(?s)^Play.*"', tv_play)

    def test_tv_playback_reveals_hidden_chrome_with_center_before_checking_pause(self) -> None:
        flow = (ROOT / ".maestro/flows/05_playback.yaml").read_text()
        play = flow.index('visible: "(?s)^Play.*"')
        android = flow.index('platform: Android', play)
        tv_route = flow.index('true: ${output.useTvRemoteNavigation}', android)
        overview = flow.index('notVisible: "Overview"', tv_route)
        loading = flow.index('notVisible: "Loading video"', overview)
        hidden_controls = flow.index('assertNotVisible: "(?s)^(Play|Pause)$"', loading)
        reveal = flow.index('pressKey: "Remote Dpad Center"', hidden_controls)
        surfaced_control = flow.index('visible: "(?s)^(?:Play|Pause)$"', reveal)
        resume = flow.index('visible: "(?s)^Play$"', surfaced_control)
        center = flow.index('pressKey: "Remote Dpad Center"', resume)
        pause = flow.index('visible: "Pause"', center)

        self.assertLess(overview, loading)
        self.assertLess(loading, hidden_controls)
        self.assertLess(hidden_controls, reveal)
        self.assertLess(reveal, surfaced_control)
        self.assertLess(surfaced_control, resume)
        self.assertLess(resume, center)
        self.assertLess(center, pause)

    def test_tv_playback_back_returns_to_title_details_after_hiding_controls(self) -> None:
        flow = (ROOT / ".maestro/flows/05_playback.yaml").read_text()
        first_pause = flow.index('visible: "Pause"')
        tv_exit = flow.index('true: ${output.useTvRemoteNavigation}', first_pause)
        first_back = flow.index('pressKey: "back"', tv_exit)
        hidden = flow.index('notVisible: "(?s)^Pause$"', first_back)
        second_back = flow.index('pressKey: "back"', hidden)
        title_details = flow.index('visible: "(?s).*Mark watched.*"', hidden)
        play = flow.index('visible: "(?s)^Play.*"', title_details)

        self.assertLess(first_back, hidden)
        self.assertLess(hidden, second_back)
        self.assertLess(second_back, title_details)
        self.assertLess(title_details, play)
        self.assertEqual(flow[tv_exit:title_details].count('pressKey: "back"'), 2)

    def test_search_flow_uses_remote_focus_for_icon_only_tv_navigation(self) -> None:
        flow = (ROOT / ".maestro/flows/04_search.yaml").read_text()

        self.assertIn('TV_REMOTE_NAV: ${MAESTRO_TV_REMOTE_NAV || "false"}', flow)
        remote_navigation = flow[flow.index("true: ${output.useTvRemoteNavigation}"):]
        self.assertIn('times: 4\n          while:\n            notVisible: "Search"', remote_navigation)
        self.assertIn('pressKey: "Remote Dpad Left"', remote_navigation)
        self.assertIn('waitForAnimationToEnd:', remote_navigation)
        self.assertIn('assertVisible: "Search"', remote_navigation)
        self.assertIn('tapOn: "Search"', remote_navigation)
        self.assertNotIn('pressKey: "Remote Dpad Up"', remote_navigation)
        self.assertNotIn('focused: true', remote_navigation)
        self.assertIn('- tapOn: "(?s)^Search.*"', flow)
        self.assertIn('visible: "Search movies, shows, music..."', flow)

    def test_codec_sample_reveals_controls_and_confirms_play_after_pause(self) -> None:
        flow = (ROOT / ".maestro/subflows/open_codec_sample.yaml").read_text()

        pause_tap = flow.index('text: "Pause"')
        reveal_controls = flow.index("file: reveal_playback_controls.yaml")
        play_action = flow.index('visible: "Play"')
        track_button = flow.index('visible: "(?s)^.*Audio & Subtitles$"')

        self.assertLess(pause_tap, reveal_controls)
        self.assertLess(reveal_controls, play_action)
        self.assertLess(reveal_controls, track_button)
        self.assertNotIn('visible: "Paused"', flow)

    def test_codec_track_flows_allow_late_native_subtitle_selection(self) -> None:
        normal = (ROOT / ".maestro/subflows/switch_codec_tracks.yaml").read_text()
        deep = (ROOT / ".maestro/subflows/switch_codec_tracks_deep.yaml").read_text()

        self.assertEqual(normal.count('timeout: 35000'), 2)
        self.assertEqual(deep.count('visible: "${SUBTITLE_TRACK}"\n    timeout: 35000'), 3)

    def test_truehd_codec_flow_switches_to_the_alternate_ac3_track(self) -> None:
        flow = (ROOT / ".maestro/media_flows/01_dv_uhd.yaml").read_text()
        match = re.search(r'AUDIO_TRACK: "([^"]+)"', flow)

        self.assertIsNotNone(match)
        self.assertIn("AC3", match.group(1))
        self.assertNotIn("TrueHD", match.group(1))
        self.assertNotIn("Surround", match.group(1))

    def test_pending_track_choice_regression_waits_past_maestro_control_window(self) -> None:
        flow = (ROOT / ".maestro/regression_flows/08_track_choice_survives_pending_pass.yaml").read_text()

        reveal = flow.index("- runFlow: ../subflows/reveal_playback_controls.yaml")
        either_state = flow.index('visible: "(?s)^(?:Play|Pause)$"')
        pause_branch = flow.index('visible: "(?s)^Pause$"', either_state)
        pause_tap = flow.index('text: "(?s)^Pause$"', pause_branch)
        play_wait = flow.index('visible: "(?s)^Play$"', pause_tap)
        play_tap = flow.index('text: "(?s)^Play$"', play_wait)
        playing_wait = flow.index('visible: "(?s)^Pause$"', play_tap)
        self.assertIn("Maestro-only OSD\n# stays visible for 90s", flow)
        self.assertEqual(flow.count("- runFlow: ../subflows/reveal_playback_controls.yaml"), 2)
        self.assertLess(reveal, either_state)
        self.assertLess(either_state, pause_branch)
        self.assertLess(pause_branch, pause_tap)
        self.assertLess(pause_tap, play_wait)
        self.assertLess(play_wait, play_tap)
        self.assertLess(play_tap, playing_wait)
        controls_hidden = flow.index('notVisible: "(?s)^.*Audio & Subtitles$"\n    timeout: 120000')
        reveal_after_timeout = flow.rindex("- runFlow: ../subflows/reveal_playback_controls.yaml")
        track_after_timeout = flow.index('visible: "(?s)^.*Audio & Subtitles$"', reveal_after_timeout)
        self.assertLess(playing_wait, controls_hidden)
        self.assertLess(controls_hidden, reveal_after_timeout)
        self.assertLess(reveal_after_timeout, track_after_timeout)
        self.assertNotIn("point: 50%, 50%", flow[controls_hidden:track_after_timeout])

    def test_language_picker_flow_uses_general_settings_in_each_locale(self) -> None:
        flow = (ROOT / ".maestro/regression_flows/09_language_picker_locales.yaml").read_text()

        english_general = flow.index('- tapOn: "(?s)^General.*"')
        english_language = flow.index('- tapOn: "(?s)^Language.*"')
        turkish_general = flow.index('- tapOn: "(?s)^Genel.*"')
        turkish_language = flow.index('- tapOn: "(?s)^Dil.*"')
        self.assertLess(english_general, english_language)
        self.assertLess(turkish_general, turkish_language)
        self.assertEqual(flow.count('- tapOn: "(?s)^Language.*"'), 1)
        self.assertEqual(flow.count('- tapOn: "(?s)^Dil.*"'), 1)

    def test_settings_search_flow_covers_every_catalog_destination(self) -> None:
        catalog = (ROOT / "lib/screens/settings/settings_search_catalog.dart").read_text()
        flow = (ROOT / ".maestro/subflows/settings_search_destinations.yaml").read_text()

        destinations = set(re.findall(r"destination: SettingsDestination\.(\w+)", catalog))
        destinations.discard("app")  # This entry filters the already-open Settings screen.
        covered = set(re.findall(r"^# destination: (\w+)$", flow, re.MULTILINE))

        self.assertEqual(covered, destinations)
        self.assertEqual(
            flow.count("- runFlow: open_settings_search.yaml"),
            len(destinations),
            "Each destination should open a reset Settings search before selecting its route.",
        )
        search = (ROOT / ".maestro/subflows/open_settings_search.yaml").read_text()
        self.assertIn('visible: "Search · Settings"', search)
        self.assertIn('visible: "Clear"', search)
        self.assertIn('- hideKeyboard', search)
        asserted = re.findall(r'^- assertVisible: "([^"]+)"$', flow, re.MULTILINE)
        for title in (
            "Features on this device",
            "General",
            "Appearance",
            "Video Playback",
            "Accessibility",
            "Theme",
            "Subtitle Styling",
            "Preferred subtitle languages",
            "External Player",
            "mpv.conf",
            "Home layout",
            "Parental Controls",
            "Service settings",
            "Connectors",
        ):
            with self.subTest(title=title):
                self.assertIn(f'element: "{title}"', flow)
                self.assertTrue(
                    any(
                        value == title or re.fullmatch(rf"\(\?s\)\^{re.escape(title)}\.\*", value)
                        for value in asserted
                    ),
                    f"No heading assertion for settings destination {title!r}",
                )

    def test_settings_flow_opens_games_and_exercises_manual_host_validation(self) -> None:
        flow = (ROOT / ".maestro/subflows/settings_deep_checks.yaml").read_text()

        for interaction in (
            'tapOn: "(?s)^.*?, Open, Games$"',
            'assertVisible: "Bring your games together"',
            'tapOn: "Game connections"',
            'assertVisible: "Your computers"',
            'tapOn: "Add computer"',
            'assertVisible: "IP address or hostname"',
            'assertVisible: "MAC address (optional)"',
            'tapOn: "Save computer"',
            'assertVisible: "Enter a valid hostname or IP address, without a URL, and a port from 1 to 65534."',
            'text: "(?s)^Streaming service.*Sunshine / Moonlight$"',
            'tapOn: "Steam Remote Play"',
            'tapOn: "(?s)^Show Games for this profile.*"',
            'tapOn: "(?s)^Linked catalog titles.*"',
            'visible: "No matches found"',
        ):
            with self.subTest(interaction=interaction):
                self.assertIn(interaction, flow)

        scroll_back_to_categories = flow.index(
            '- scrollUntilVisible:\n    element: "(?s)^Games$"'
        )
        first_games_category = flow.index('- tapOn: "Games"', scroll_back_to_categories)
        self.assertIn('direction: UP', flow[scroll_back_to_categories:first_games_category])

        first_service_settings = flow.index('tapOn: "Service settings"')
        return_to_connectors = flow.index('visible: "(?s)^Connectors.*"', first_service_settings)
        games_category = flow.index('- tapOn: "Games"', return_to_connectors)
        open_games = flow.index('- tapOn: "(?s)^.*?, Open, Games$"', return_to_connectors)
        self.assertLess(games_category, open_games)
        self.assertLess(flow.index('tapOn: "Game connections"'), flow.index('assertVisible: "Your computers"'))
        game_connections_back = flow.index(
            '- back\n- extendedWaitUntil:\n    visible: "(?s)^Games.*"',
            flow.index('tapOn: "Game connections"'),
        )
        connectors_back = flow.index(
            '- back\n- extendedWaitUntil:\n    visible: "(?s)^Connectors.*"',
            game_connections_back,
        )
        self.assertLess(game_connections_back, connectors_back)

        linked_catalog = flow.index('- tapOn: "(?s)^Linked catalog titles.*"')
        empty_catalog = flow.index('visible: "No matches found"', linked_catalog)
        service_settings_restored = flow.index('visible: "(?s)^Service settings.*"', empty_catalog)
        connectors_restored = flow.index('visible: "(?s)^Connectors.*"', service_settings_restored)
        self.assertLess(linked_catalog, empty_catalog)
        self.assertLess(empty_catalog, service_settings_restored)
        self.assertLess(service_settings_restored, connectors_restored)


if __name__ == "__main__":
    unittest.main()
