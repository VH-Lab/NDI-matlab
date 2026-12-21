#!/usr/bin/env python3
"""Check that the Soph end-to-end shards cover the corpus once and agree.

Run (what test-eta-migrate-soph.yml's soph_shards_agree job does):

    python3 -I .github/scripts/soph_shards_agree.py --dir <downloaded artifacts> \
        --shards N --corpus-docs 101427

<dir> holds, for every shard K (in any subfolder), the two files each shard
job uploads:

  soph-ids-shard<K>.json   written by TestMigrateLocalEtaSoph/
                           testTheMintedIdsAreWrittenForTheShardComparison:
                           shard_index, shard_count, source_documents (v1
                           documents the shard read), documents, ids (sorted
                           base.ids of the migrated destination), classes
  Soph.shard<K>.json       the shard's manifest from DID-matlab
                           tools/shard_corpus.py (kept_files, docs_kept,
                           docs_in_corpus, shard_index, shard_count, ...)

WHY (VH-Lab/NDI-matlab#1442). The whole corpus no longer migrates inside one
job, so it is migrated in shards of whole sessions, one job each. A shard's
own assertions say nothing about whether the shards together are the corpus,
or whether two shards that mint the same id mean the same thing by it. This
checks both, the way B's two-runs job compares its two runs
(VH-Lab/NDI-matlab#1461, ndi.unittest.migrate.verifySameMintedIds):

  1. every shard 0..N-1 reported, once, with both files, cut as N shards;
  2. the manifests partition the corpus: no v1 file in two shards, and the
     shards' files together are the corpus (CORPUS_DOCS of them);
  3. each shard read the documents its manifest names (source_documents ==
     docs_kept) and wrote a non-empty, duplicate-free id list, one class each;
  4. WHERE THE SHARDS OVERLAP: an id minted in more than one shard names the
     same class in every one of them ([migration reliability practices] (b):
     a minted id is derived from its v1 source id and its role, so one id is
     one document).

DENOMINATORS FIRST: shards found, documents per shard, ids per shard, distinct
ids, ids in more than one shard (by class). Exit 1 on any failure, after
printing everything; exit 2 on a usage error.
"""
from __future__ import annotations

import argparse
import json
import os
import re
import sys

IDS_RE = re.compile(r"^soph-ids-shard(\d+)\.json$")
MANIFEST_RE = re.compile(r"^Soph\.shard(\d+)\.json$")


def find_files(root):
    """{shard index: [paths]} for the ids files and for the manifests."""
    ids, manifests = {}, {}
    for dp, _, fns in os.walk(root):
        for fn in sorted(fns):
            m = IDS_RE.match(fn)
            if m:
                ids.setdefault(int(m.group(1)), []).append(os.path.join(dp, fn))
            m = MANIFEST_RE.match(fn)
            if m:
                manifests.setdefault(int(m.group(1)), []).append(os.path.join(dp, fn))
    return ids, manifests


def load(path):
    with open(path, encoding="utf-8") as fh:
        return json.load(fh)


def as_list(v):
    # MATLAB's jsonencode writes a one-element cell as a list, but a bare
    # string where a char was given; accept both
    if isinstance(v, list):
        return v
    if v is None:
        return []
    return [v]


def check(root, n_shards, corpus_docs, out=print):
    """Returns the list of failures (empty: the shards agree)."""
    fails = []
    ids_files, manifest_files = find_files(root)
    out("DENOMINATOR: %d shard(s) expected; ids files for %d shard(s), manifests for "
        "%d shard(s), under %s" % (n_shards, len(ids_files), len(manifest_files), root))

    expected = set(range(n_shards))
    for label, found in (("ids file", ids_files), ("manifest", manifest_files)):
        missing = sorted(expected - set(found))
        extra = sorted(set(found) - expected)
        twice = sorted(k for k, v in found.items() if len(v) > 1)
        if missing:
            fails.append("no %s for shard(s) %s (did that job finish its test?)"
                         % (label, missing))
        if extra:
            fails.append("%s for shard(s) %s, outside 0..%d" % (label, extra, n_shards - 1))
        if twice:
            fails.append("more than one %s for shard(s) %s" % (label, twice))

    manifests, shard_ids = {}, {}
    for k in sorted(expected):
        if k in manifest_files and len(manifest_files[k]) == 1:
            manifests[k] = load(manifest_files[k][0])
        if k in ids_files and len(ids_files[k]) == 1:
            shard_ids[k] = load(ids_files[k][0])

    # 2. the manifests partition the corpus
    owner = {}
    for k, m in sorted(manifests.items()):
        if int(m.get("shard_index", -1)) != k or int(m.get("shard_count", -1)) != n_shards:
            fails.append("manifest of shard %d says shard %s of %s"
                         % (k, m.get("shard_index"), m.get("shard_count")))
        if int(m.get("docs_in_corpus", -1)) != corpus_docs:
            fails.append("manifest of shard %d was cut from %s document(s), not %d"
                         % (k, m.get("docs_in_corpus"), corpus_docs))
        kept = as_list(m.get("kept_files"))
        if len(kept) != int(m.get("docs_kept", -1)):
            fails.append("manifest of shard %d lists %d file(s) and says docs_kept %s"
                         % (k, len(kept), m.get("docs_kept")))
        for f in kept:
            if f in owner:
                fails.append("v1 file %s is in shard %d and shard %d" % (f, owner[f], k))
            else:
                owner[f] = k
    if len(manifests) == n_shards:
        out("CORPUS: the %d shard(s) hold %d distinct v1 file(s); the corpus holds %d"
            % (n_shards, len(owner), corpus_docs))
        if len(owner) != corpus_docs:
            fails.append("the shards hold %d distinct v1 file(s), the corpus %d"
                         % (len(owner), corpus_docs))

    # 3. each shard's ids
    classes_of = {}          # id -> {shard: class}
    for k, s in sorted(shard_ids.items()):
        ids = as_list(s.get("ids"))
        classes = as_list(s.get("classes"))
        docs = int(s.get("documents", -1))
        src = s.get("source_documents")
        man = manifests.get(k, {})
        out("SHARD %d: %s v1 document(s) read (manifest: %s), %d id(s) written"
            % (k, src, man.get("docs_kept", "no manifest"), len(ids)))
        if int(s.get("shard_index", -2)) != k or int(s.get("shard_count", -2)) != n_shards:
            fails.append("ids file of shard %d says shard %s of %s"
                         % (k, s.get("shard_index"), s.get("shard_count")))
        if man and src != man.get("docs_kept"):
            fails.append("shard %d read %s v1 document(s); its manifest names %s"
                         % (k, src, man.get("docs_kept")))
        if not ids:
            fails.append("shard %d wrote no id" % k)
        if len(ids) != docs or len(classes) != len(ids):
            fails.append("shard %d: %d id(s), %d class(es), documents %d"
                         % (k, len(ids), len(classes), docs))
            continue
        if len(set(ids)) != len(ids):
            fails.append("shard %d: %d id(s) appear twice in its own destination"
                         % (k, len(ids) - len(set(ids))))
        for i, c in zip(ids, classes):
            classes_of.setdefault(i, {})[k] = c

    # 4. where the shards overlap
    shared = {i: by for i, by in classes_of.items() if len(by) > 1}
    differ = {i: by for i, by in shared.items() if len(set(by.values())) > 1}
    out("IDS: %d distinct id(s) over %d shard(s); %d in more than one shard; "
        "%d of those name a different class in different shards"
        % (len(classes_of), len(shard_ids), len(shared), len(differ)))
    by_class = {}
    for i, by in shared.items():
        key = " / ".join(sorted(set(by.values())))
        by_class.setdefault(key, []).append(i)
    for key in sorted(by_class):
        hit = sorted(by_class[key])
        out("  in more than one shard: %d %s (e.g. %s)" % (len(hit), key, ", ".join(hit[:3])))
    for i in sorted(differ)[:20]:
        fails.append("id %s names a different class in different shards: %s"
                     % (i, ", ".join("shard %d %s" % (k, c) for k, c in sorted(differ[i].items()))))
    if len(differ) > 20:
        fails.append("... and %d more id(s) naming a different class" % (len(differ) - 20))
    return fails


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--dir", required=True, help="folder holding every shard's files")
    ap.add_argument("--shards", type=int, required=True, help="number of shards cut")
    ap.add_argument("--corpus-docs", type=int, required=True,
                    help="v1 documents in the corpus (Soph: 101427)")
    a = ap.parse_args(argv)
    if a.shards < 2 or a.corpus_docs < 1:
        print("ERROR: --shards must be 2 or more and --corpus-docs positive", file=sys.stderr)
        return 2
    if not os.path.isdir(a.dir):
        print("ERROR: --dir %s is not a folder" % a.dir, file=sys.stderr)
        return 2
    fails = check(a.dir, a.shards, a.corpus_docs)
    if fails:
        print("FAILED: %d problem(s)" % len(fails))
        for f in fails:
            print("  " + f)
        return 1
    print("OK: the %d shard(s) are the corpus, each once, and agree where they overlap"
          % a.shards)
    return 0


if __name__ == "__main__":
    sys.exit(main())
