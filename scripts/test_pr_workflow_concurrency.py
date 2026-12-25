"""Keep automatic checks isolated for public pull requests."""

from pathlib import Path
import unittest

import yaml


WORKFLOWS = Path(__file__).resolve().parents[1] / ".github/workflows"


def triggers(path):
    events = yaml.load(path.read_text(encoding="utf-8"), Loader=yaml.BaseLoader)["on"]
    if isinstance(events, str):
        events = [events]
    return dict.fromkeys(events) if isinstance(events, list) else events


class IntegrationWorkflowConcurrencyTests(unittest.TestCase):
    def test_no_unreviewed_or_untrusted_automation_events(self):
        for path in WORKFLOWS.glob("*.y*ml"):
            with self.subTest(workflow=path.name):
                events = triggers(path)
                for event in events:
                    self.assertNotIn(event, {"merge_group", "issue_comment", "check_run", "check_suite"})
                if "push" in events:
                    self.assertEqual(events["push"].get("branches"), ["main"])

    def test_review_suite_runs_for_main_pull_requests_and_manually(self):
        events = triggers(WORKFLOWS / "pull-request.yml")
        self.assertEqual(set(events), {"pull_request", "workflow_dispatch"})
        self.assertEqual(events["pull_request"].get("branches"), ["main"])
        self.assertEqual(events["pull_request"].get("types"), ["opened", "synchronize", "reopened"])

    def test_specialist_suites_keep_public_pr_manual_and_main_checks(self):
        for name in ("android-native-checks", "apple-compile", "native-lint", "native-patches"):
            with self.subTest(workflow=name):
                events = triggers(WORKFLOWS / f"{name}.yml")
                self.assertIn("pull_request", events)
                self.assertIn("workflow_dispatch", events)
                self.assertEqual(events["push"]["branches"], ["main"])


if __name__ == "__main__":
    unittest.main()
