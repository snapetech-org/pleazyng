from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[2]


class MaestroFlowContractTests(unittest.TestCase):
    def test_logout_preserves_authenticated_session_and_returns_home_first(self) -> None:
        flow = (ROOT / ".maestro/flows/08_logout.yaml").read_text()

        self.assertIn("- launchApp\n", flow)
        self.assertIn(
            'visible: "Sign in with Plex"\n    file: ../subflows/onboard_jellyfin.yaml',
            flow,
        )
        home_recovery = 'while:\n      notVisible: "Discover"'
        self.assertIn(home_recovery, flow)
        self.assertLess(flow.index(home_recovery), flow.index('text: "Log out"'))
        self.assertIn('assertNotVisible: "Discover"', flow)

    def test_codec_track_flow_checks_the_track_panel_not_the_chapter_sheet(self) -> None:
        flow = (ROOT / ".maestro/subflows/switch_codec_tracks.yaml").read_text()

        self.assertIn('- assertNotVisible: "Chapters and bookmarks"', flow)
        self.assertLess(flow.index('assertVisible: "${SUBTITLE_TRACK}"'), flow.index('text: "${AUDIO_TRACK}"'))


if __name__ == "__main__":
    unittest.main()
