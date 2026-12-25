import re
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
TASK_FUNCTIONS = (
    ROOT
    / "packages/background_downloader/ios/background_downloader/Sources/"
    / "background_downloader/TaskFunctions.swift"
)


class CredentialedDownloadExceptionRedactionTest(unittest.TestCase):
    def test_terminal_status_uses_sanitized_exception(self):
        source = TASK_FUNCTIONS.read_text(encoding="utf-8")
        match = re.search(
            r"let finalTaskException =(?P<expression>.*?)\n\s*let statusUpdate =",
            source,
            flags=re.DOTALL,
        )
        self.assertIsNotNone(match, "terminal exception selection was not found")
        expression = match.group("expression")
        self.assertIn("safeTaskException", expression)
        self.assertNotIn("taskException", expression)
        self.assertIn("exception: status == .failed ? finalTaskException : nil", source)

    def test_credentialed_status_redacts_body_and_headers(self):
        source = TASK_FUNCTIONS.read_text(encoding="utf-8")
        self.assertRegex(source, r"let safeResponseBody = credentialedTask \? nil : responseBody")
        self.assertRegex(
            source,
            r"let safeResponseHeaders = credentialedTask \? nil : responseHeaders",
        )
        self.assertIn("responseBody: safeResponseBody", source)
        self.assertIn("lowerCasedStringStringMap(safeResponseHeaders)", source)


if __name__ == "__main__":
    unittest.main()
