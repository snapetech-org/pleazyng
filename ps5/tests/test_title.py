from pathlib import Path
import json
import sys
import unittest
import subprocess
import tempfile

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from check_title import PROJECT, TITLE, catalog_snapshot, check_catalog, check_store


class TitleCheck(unittest.TestCase):
    def setUp(self):
        self.tree = {"sha": "1" * 40, "truncated": False,
                     "tree": [{"type": "blob", "path": f"apps/PPSA{i:05}.json"} for i in range(210)]}
        self.own = {"titleid": TITLE, "source_repo": "https://" + PROJECT}

    def test_snapshot_reads_only_tracked_catalog(self):
        with tempfile.TemporaryDirectory() as repo, tempfile.TemporaryDirectory() as mirror:
            def git(*args):
                subprocess.run(["git", "-C", repo, *args], check=True)
            git("init", "-qb", "main")
            folder = Path(repo, "apps")
            folder.mkdir()
            (folder / "PPSA98637.json").write_text("{}")
            git("add", "apps")
            git("-c", "user.name=Test", "-c", "user.email=test@example.com", "commit", "-qm", "Catalog")
            (folder / "untracked.json").write_text("{}")
            tree = catalog_snapshot(mirror, repo)
            self.assertEqual(tree["tree"], [{"type": "blob", "path": "apps/PPSA98637.json"}])
            self.assertFalse(Path(mirror, "apps").exists())

    def test_exclusive_and_own_listing(self):
        self.assertEqual(check_catalog(TITLE, self.tree, None), 210)
        self.tree["tree"].append({"type": "blob", "path": f"apps/{TITLE}.json"})
        self.assertEqual(check_catalog(TITLE, self.tree, lambda _: self.own), 211)
        for repo in (None, "https://github.com/other/pleazyng"):
            with self.assertRaisesRegex(ValueError, "reserved"):
                check_catalog(TITLE, self.tree, lambda _: dict(self.own, source_repo=repo))

    def test_shared_ids_and_incomplete_records(self):
        self.tree["tree"].append({"type": "blob", "path": f"apps/{TITLE}-other.json"})
        with self.assertRaisesRegex(ValueError, "reserved"):
            check_catalog(TITLE, self.tree, lambda _: {"titleid": TITLE})
        for tree in (dict(self.tree, truncated=True), dict(self.tree, tree=[])):
            with self.assertRaises(ValueError):
                check_catalog(TITLE, tree, None)
        for bad in ["PPSA99999", "PPSA1234", "PPSA00000/", "CUSA00000"]:
            with self.assertRaises(ValueError):
                check_catalog(bad, self.tree, None)

    def test_retail_and_missing_index(self):
        entries = b"".join(json.dumps(["Game", {"href": f"UP0001-PPSA{i:05}_00-TEST"}]).encode() + b"\n"
                           for i in range(5000))
        self.assertEqual(check_store(TITLE, entries), 5000)
        with self.assertRaisesRegex(ValueError, "retail index"):
            check_store(TITLE, entries + f'["Title", {{"href": "UP0001-{TITLE}_00-TEST"}}]'.encode())
        with self.assertRaisesRegex(ValueError, "Incomplete"):
            check_store(TITLE, b"[]")
