import unittest

from flutter_test_shard import build_test_command


class FlutterTestShardCommandTests(unittest.TestCase):
    def test_runs_one_test_file_at_a_time_on_shared_workers(self):
        self.assertEqual(
            build_test_command(['test/database/app_database_test.dart']),
            [
                'scripts/run_tests.sh',
                '-j',
                '1',
                '--timeout=120s',
                'test/database/app_database_test.dart',
            ],
        )


if __name__ == '__main__':
    unittest.main()
