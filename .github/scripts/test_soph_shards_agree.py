#!/usr/bin/env python3
"""Tests for soph_shards_agree.py, on shard files built in a temp folder.

Run: python3 -I .github/scripts/test_soph_shards_agree.py
(test-eta-migrate-soph.yml's soph_shards_agree job runs it before the real
comparison). Each case starts from three shards that agree and breaks one
thing; the checker must pass the first and fail every other.
"""
from __future__ import annotations

import json
import os
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import soph_shards_agree as agree  # noqa: E402

CORPUS = 9


def shards():
    """Three shards of a 9-document corpus; 'sw1' is minted in shards 0 and 1."""
    files = [["a1.json", "a2.json", "a3.json"], ["b1.json", "b2.json"],
             ["c1.json", "c2.json", "c3.json", "c4.json"]]
    ids = [(["e1", "e2", "sw1"], ["entity", "assertion", "entity"]),
           (["f1", "sw1"], ["observation", "entity"]),
           (["g1", "g2"], ["entity", "relation"])]
    out = []
    for k in range(3):
        m = {"tool": "tools/shard_corpus.py", "mode": "whole_session_shard",
             "shard_index": k, "shard_count": 3, "docs_in_corpus": CORPUS,
             "docs_kept": len(files[k]), "kept_files": files[k]}
        i = {"shard_index": k, "shard_count": 3, "source_documents": len(files[k]),
             "ids": ids[k][0], "classes": ids[k][1], "documents": len(ids[k][0])}
        out.append((m, i))
    return out


def write(root, data, skip=()):
    for k, (m, i) in enumerate(data):
        d = os.path.join(root, "soph-ids-shard%d-of-3" % k)
        os.makedirs(d, exist_ok=True)
        if ("manifest", k) not in skip:
            with open(os.path.join(d, "Soph.shard%d.json" % k), "w") as fh:
                json.dump(m, fh)
        if ("ids", k) not in skip:
            with open(os.path.join(d, "soph-ids-shard%d.json" % k), "w") as fh:
                json.dump(i, fh)


def run(data, skip=()):
    with tempfile.TemporaryDirectory() as root:
        write(root, data, skip)
        lines = []
        return agree.check(root, 3, CORPUS, out=lines.append), lines


class TestSophShardsAgree(unittest.TestCase):

    def test_shards_that_agree_pass_and_report_the_overlap(self):
        fails, lines = run(shards())
        self.assertEqual(fails, [])
        self.assertTrue(lines[0].startswith("DENOMINATOR: 3 shard(s) expected"))
        self.assertTrue(any("1 in more than one shard; 0 of those" in l for l in lines), lines)

    def test_a_shared_id_naming_two_classes_fails(self):
        data = shards()
        data[1][1]["classes"] = ["observation", "assertion"]
        fails, _ = run(data)
        self.assertTrue(any("sw1 names a different class" in f for f in fails), fails)

    def test_a_missing_shard_fails(self):
        fails, _ = run(shards(), skip={("ids", 2)})
        self.assertTrue(any("no ids file for shard(s) [2]" in f for f in fails), fails)
        fails, _ = run(shards(), skip={("manifest", 0)})
        self.assertTrue(any("no manifest for shard(s) [0]" in f for f in fails), fails)

    def test_a_file_in_two_shards_fails(self):
        data = shards()
        data[2][0]["kept_files"] = ["a1.json", "c2.json", "c3.json", "c4.json"]
        fails, _ = run(data)
        self.assertTrue(any("a1.json is in shard 0 and shard 2" in f for f in fails), fails)

    def test_shards_that_do_not_cover_the_corpus_fail(self):
        data = shards()
        data[2][0]["kept_files"] = ["c1.json", "c2.json", "c3.json"]
        data[2][0]["docs_kept"] = 3
        data[2][1]["source_documents"] = 3
        fails, _ = run(data)
        self.assertTrue(any("hold 8 distinct v1 file(s), the corpus 9" in f for f in fails), fails)

    def test_a_shard_that_read_other_than_its_manifest_fails(self):
        data = shards()
        data[0][1]["source_documents"] = 101427
        fails, _ = run(data)
        self.assertTrue(any("shard 0 read 101427" in f for f in fails), fails)

    def test_an_empty_or_inconsistent_id_list_fails(self):
        data = shards()
        data[2][1].update(ids=[], classes=[], documents=0)
        fails, _ = run(data)
        self.assertTrue(any("shard 2 wrote no id" in f for f in fails), fails)
        data = shards()
        data[2][1]["documents"] = 5
        fails, _ = run(data)
        self.assertTrue(any("shard 2: 2 id(s), 2 class(es), documents 5" in f for f in fails), fails)

    def test_a_wrong_corpus_or_shard_count_fails(self):
        data = shards()
        data[1][0]["docs_in_corpus"] = 10
        fails, _ = run(data)
        self.assertTrue(any("cut from 10 document(s), not 9" in f for f in fails), fails)
        data = shards()
        data[1][1]["shard_count"] = 6
        fails, _ = run(data)
        self.assertTrue(any("ids file of shard 1 says shard 1 of 6" in f for f in fails), fails)

    def test_a_duplicate_id_within_a_shard_fails(self):
        data = shards()
        data[0][1].update(ids=["e1", "e1", "sw1"])
        fails, _ = run(data)
        self.assertTrue(any("1 id(s) appear twice" in f for f in fails), fails)

    def test_main_exit_codes(self):
        with tempfile.TemporaryDirectory() as root:
            write(root, shards())
            self.assertEqual(agree.main(["--dir", root, "--shards", "3",
                                         "--corpus-docs", str(CORPUS)]), 0)
            self.assertEqual(agree.main(["--dir", root, "--shards", "3",
                                         "--corpus-docs", "10"]), 1)
            self.assertEqual(agree.main(["--dir", root, "--shards", "1",
                                         "--corpus-docs", str(CORPUS)]), 2)


if __name__ == "__main__":
    unittest.main(verbosity=2)
