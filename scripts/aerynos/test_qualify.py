import unittest

from PIL import Image, ImageDraw

from aerynos.qualify import (
    PLAYBACK_DETAIL_TEXT,
    changed_video_fraction,
    initial_setup_action,
    playback_video_pixels,
    visible_text_matches,
)


class InitialSetupActionTests(unittest.TestCase):
    def test_fresh_desktop_chooses_start_fresh_before_server_sign_in(self):
        self.assertEqual(
            initial_setup_action({'Import an existing media library?', 'Start fresh', 'Choose a database'}),
            'Start fresh',
        )

    def test_existing_setup_does_not_choose_start_fresh(self):
        self.assertIsNone(initial_setup_action({'Connect to Jellyfin'}))

    def test_unknown_setup_fails_closed_to_existing_timeout_diagnostic(self):
        self.assertIsNone(initial_setup_action({'Something unexpected'}))


class PlaybackVideoPixelTests(unittest.TestCase):
    def test_transient_player_overlay_does_not_count_as_video_motion(self):
        before = Image.new('RGB', (1280, 800), (30, 60, 90))
        after = before.copy()
        ImageDraw.Draw(after).rectangle((0, 150, 1279, 219), fill=(250, 240, 230))
        ImageDraw.Draw(after).rectangle((0, 620, 1279, 799), fill=(240, 230, 220))

        self.assertEqual(
            changed_video_fraction(playback_video_pixels(before), playback_video_pixels(after)),
            0,
        )

    def test_video_frame_change_is_detected(self):
        before = Image.new('RGB', (1280, 800), (30, 60, 90))
        after = before.copy()
        ImageDraw.Draw(after).rectangle((300, 300, 600, 500), fill=(250, 240, 230))

        self.assertGreater(
            changed_video_fraction(playback_video_pixels(before), playback_video_pixels(after)),
            0.02,
        )


class VisibleTextMatchTests(unittest.TestCase):
    def test_playback_detail_marker_matches_the_rendered_description(self):
        rendered_description = "A deterministic movie used to verify Plezy's end-to-end flows."

        self.assertTrue(visible_text_matches(PLAYBACK_DETAIL_TEXT, rendered_description))
        self.assertFalse(
            visible_text_matches('A deterministic movie used to verify Pleazy', rendered_description)
        )


if __name__ == '__main__':
    unittest.main()
