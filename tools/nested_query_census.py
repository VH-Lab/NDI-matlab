#!/usr/bin/env python3
"""Census of nested-path query strings in NDI-matlab's code. Report only.

Decided by Jess Haley, 2026-12-02 [queries rewritten to flat paths by hand]
(did-schema docs/plans/did_v2_go_forward_class_audit.md; the flat-layout plan,
Waltham-Data-Science/did-schema#414): no query path is rewritten
automatically and nested and flat paths are not OR-ed; every query in code is
rewritten by hand to its flat path, found by a census. This is that census for
NDI-matlab (step 4 of the plan), adapted from DID-matlab's
tools/nested_query_census.py (VH-Lab/DID-matlab#576). It gives the step a
denominator: every query constructor call in the `.m` files, and, for each
literal field path, whether it is a nested `<class>.<field>` path.

What NDI adds to DID's census:
  - NDI's query helpers, whose first argument is a field path too:
    `ndi.v2.blockQuery(`, `ndi.v2.fieldQuery(`, `ndi.v2.termQuery(`,
    `ndi.v2.vocabQuery(`, and the class-qualified forms
    `ndi.v2.classFieldQuery(` / `ndi.v2.layoutPath(` (class, flat path);
  - a first argument written as a cell `{class, 'flat.path'}` (the helpers'
    class-qualified form) is counted as `class-qualified`: the call site names
    the class and the flat path apart, and the helper lays the query out by
    the schema's layout (nested on did-schema `main`, flat on a flat schema);
  - `base.*` paths are split: `base.id` (DID-matlab reads a flat document's
    `id` for it, [base.id read through the switch window]), `base.session_id`
    (DID-matlab reads the `session_id` edge for it), and any other `base.`
    field, which no V_eta `base` declares (did_v1 only).

What is counted (DENOMINATOR first, unconditionally):
  - every `.m` file under src/, tests/, tests_symmetry/ and tools/;
  - every call of a query constructor: `did2.query(`, `did.query(`,
    `ndi.query(`, `did2.query.searchstruct(`, `did.query.searchstruct(`;
  - each call's FIRST argument (the field path), classified as
      literal       a quoted string ('...' or "..."); the path is read;
      non-literal   anything else (a variable, an expression): NOT MEASURED,
                    listed by file so a reader can follow it by hand;
    and each call as in code or in a comment (% ...), counted apart.

A literal path is
  empty         '' (document-level operators: isa, depends_on, or);
  undotted      one segment ('id', 'name');
  nested        dotted, its first segment (without [*]) the name of a V_eta
                class read from did-schema (`entity.name`, `base.id`); marked
                AMBIGUOUS when that segment is also a field name some class
                declares (`method.term`, `value.count`), because then the
                same text is also a flat path;
  other dotted  dotted, its first segment no V_eta class (a carried v1
                block such as `stimulus_tuningcurve.x`, or a path read
                relative to an element inside `hasanyelement`).
Without a did-schema checkout, class names are NOT MEASURED and every dotted
path is reported as `dotted (not classified)`.

Usage:
  python3 tools/nested_query_census.py [--repo DIR] [--schemas DIR] [--json FILE]

--schemas is did-schema's `schemas` folder (or a folder of class files);
default $DID_SCHEMA_PATH, then ../did-schema/schemas next to the repo.
Exit 0 always once the files are read; 2 when the repo cannot be read.
"""

import argparse
import collections
import json
import os
import re
import sys

SCAN_DIRS = ["src", "tests", "tests_symmetry", "tools"]
CONSTRUCTORS = ["did2.query.searchstruct", "did.query.searchstruct",
                "did2.query", "did.query", "ndi.query",
                "ndi.v2.blockQuery", "ndi.v2.fieldQuery", "ndi.v2.termQuery",
                "ndi.v2.vocabQuery", "ndi.v2.classFieldQuery", "ndi.v2.layoutPath"]
CLASS_FIRST = {"ndi.v2.classFieldQuery", "ndi.v2.layoutPath"}   # (class, flat path)
CALL_RE = re.compile(r"(?<![\w.])(" + "|".join(re.escape(c) for c in CONSTRUCTORS) + r")\s*\(")
NON_CLASS_JSON = re.compile(r"(_meta\.json|^ndi_reserved_keys\.json)$")
SKIP_FOLDERS = {"registry", "generated"}


def class_and_field_names(schemas_dir):
    """(class names, field names) of the V_eta class files under SCHEMAS_DIR,
    or (None, None) when there is none."""
    if not schemas_dir or not os.path.isdir(schemas_dir):
        return None, None
    classes, fields = set(), set()
    for folder, dirs, files in os.walk(schemas_dir):
        dirs[:] = sorted(d for d in dirs if not d.startswith(".") and d not in SKIP_FOLDERS)
        for f in files:
            if not f.endswith(".json") or NON_CLASS_JSON.search(f) or f.startswith(("did_v2_", "V_eta_")):
                continue
            try:
                with open(os.path.join(folder, f), encoding="utf-8") as fh:
                    d = json.load(fh)
            except (OSError, ValueError):
                continue
            if not isinstance(d, dict) or not isinstance(d.get("document_class"), dict):
                continue
            name = d["document_class"].get("class_name")
            if not name:
                continue
            classes.add(name)
            for fd in d.get("fields") or []:
                if isinstance(fd, dict) and fd.get("name"):
                    fields.add(fd["name"])
    if not classes:
        return None, None
    return classes, fields


def default_schemas(repo):
    env = os.environ.get("DID_SCHEMA_PATH", "")
    if env:
        return env
    return os.path.join(os.path.dirname(os.path.abspath(repo)), "did-schema", "schemas")


def first_argument(text, pos):
    """The first argument of a call whose '(' ends just before POS:
    ('literal', value) for a quoted string, ('non-literal', snippet) else."""
    i = pos
    while True:
        while i < len(text) and text[i] in " \t":
            i += 1
        if text.startswith("...", i):   # MATLAB line continuation
            nl = text.find("\n", i)
            if nl < 0:
                return "non-literal", ""
            i = nl + 1
            continue
        break
    if i < len(text) and text[i] == "{":
        j = text.find("}", i)
        nl = text.find("\n", i)
        if j >= 0 and (nl < 0 or j < nl):
            return "class-qualified", text[i:j + 1]
    if i < len(text) and text[i] in "'\"":
        q = text[i]
        j = i + 1
        out = []
        while j < len(text) and text[j] != "\n":
            if text[j] == q:
                if j + 1 < len(text) and text[j + 1] == q:   # '' or "" escape
                    out.append(q)
                    j += 2
                    continue
                k = j + 1
                while k < len(text) and text[k] in " \t":
                    k += 1
                if k < len(text) and text[k] in ",)":
                    return "literal", "".join(out)
                return "non-literal", text[i:k + 1].strip()   # 'a' + b, ['a' x]
            out.append(text[j])
            j += 1
        return "non-literal", text[i:j].strip()
    end = i
    depth = 0
    while end < len(text) and text[end] != "\n":
        c = text[end]
        if c in "([{":
            depth += 1
        elif c in ")]}":
            if depth == 0:
                break
            depth -= 1
        elif c == "," and depth == 0:
            break
        end += 1
    return "non-literal", text[i:end].strip()


def in_comment(text, pos):
    """True when POS lies after a % that starts a comment on its line (a % in
    a quoted string does not)."""
    start = text.rfind("\n", 0, pos) + 1
    line = text[start:pos]
    if line.lstrip().startswith("%{") or line.lstrip().startswith("%"):
        return True
    quote = None
    for k, c in enumerate(line):
        if quote:
            if c == quote:
                quote = None
        elif c == "%":
            return True
        elif c == '"':
            quote = c
        elif c == "'":
            prev = line[k - 1] if k else " "
            if not (prev.isalnum() or prev in ")]}_.'"):   # not a transpose
                quote = c
    return False


def classify(path, classes, fields):
    if path == "base.id":
        return "base.id (DID reads a flat id)"
    if path == "base.session_id":
        return "base.session_id (DID reads the edge)"
    if path.startswith("base."):
        return "base.<other> (no V_eta base field; did_v1)"
    if path == "":
        return "empty"
    if "." not in path:
        return "undotted"
    if classes is None:
        return "dotted (not classified)"
    first = path.split(".", 1)[0].replace("[*]", "")
    if first in classes:
        if fields is not None and first in fields:
            return "nested (AMBIGUOUS: also a field name)"
        return "nested"
    return "other dotted"


def scan(repo, classes, fields):
    files = []
    for d in SCAN_DIRS:
        root = os.path.join(repo, d)
        for folder, dirs, names in os.walk(root):
            dirs[:] = sorted(x for x in dirs if not x.startswith("."))
            for n in sorted(names):
                if n.endswith(".m"):
                    files.append(os.path.join(folder, n))
    calls = []
    for f in files:
        try:
            with open(f, encoding="utf-8", errors="replace") as fh:
                text = fh.read()
        except OSError:
            continue
        rel = os.path.relpath(f, repo).replace(os.sep, "/")
        for m in CALL_RE.finditer(text):
            kind, value = first_argument(text, m.end())
            if m.group(1) in CLASS_FIRST:
                kind = "class-qualified" if kind == "literal" else kind
            elif kind == "class-qualified" and not m.group(1).startswith("ndi.v2."):
                kind = "non-literal"   # a search cell array {'field', value, ...}
            line = text.count("\n", 0, m.start()) + 1
            calls.append({
                "file": rel, "line": line, "constructor": m.group(1),
                "where": "comment" if in_comment(text, m.start()) else "code",
                "argument": kind, "path": value,
                "class": (classify(value, classes, fields) if kind == "literal"
                          else "class-qualified" if kind == "class-qualified" else "not measured"),
            })
    return files, calls


def report(repo, schemas, classes, files, calls, out=sys.stdout):
    p = lambda *a: print(*a, file=out)
    code = [c for c in calls if c["where"] == "code"]
    lit = [c for c in code if c["argument"] in ("literal", "class-qualified")]
    p(f"DENOMINATOR: {len(files)} .m file(s) under {', '.join(SCAN_DIRS)} of {repo}; "
      f"{len(calls)} query constructor call(s) ({len(code)} in code, "
      f"{len(calls) - len(code)} in comments)")
    p(f"  in code: {len(lit)} with a literal field path (a cell {{class, path}} included), "
      f"{len(code) - len(lit)} non-literal (NOT MEASURED)")
    p("  by constructor: " + ", ".join(f"{k} {n}" for k, n in sorted(
        collections.Counter(c["constructor"] for c in code).items())))
    if classes is None:
        p(f"  V_eta class names: NOT MEASURED (no class files under {schemas})")
    else:
        p(f"  V_eta class names: {len(classes)} read from {schemas}")
    by_class = collections.Counter(c["class"] for c in lit)
    p("LITERAL PATHS IN CODE, BY KIND:")
    for k in ["nested", "nested (AMBIGUOUS: also a field name)",
              "base.id (DID reads a flat id)", "base.session_id (DID reads the edge)",
              "base.<other> (no V_eta base field; did_v1)", "class-qualified",
              "other dotted", "dotted (not classified)", "undotted", "empty"]:
        if k in by_class or k in ("nested", "class-qualified", "undotted", "empty"):
            p(f"  {by_class.get(k, 0):6d}  {k}")
    nested = [c for c in lit if c["class"].startswith(("nested", "dotted"))]
    p(f"NESTED PATHS IN CODE ({len(nested)} call(s), {len({c['path'] for c in nested})} distinct path(s)), by path:")
    for path, n in sorted(collections.Counter(c["path"] for c in nested).items(), key=lambda x: (-x[1], x[0])):
        flag = " (AMBIGUOUS)" if any(c["path"] == path and "AMBIGUOUS" in c["class"] for c in nested) else ""
        p(f"  {n:6d}  {path}{flag}")
    other = [c for c in lit if c["class"] == "other dotted"]
    p(f"OTHER DOTTED PATHS IN CODE ({len(other)} call(s); first segment no V_eta class), by path:")
    for path, n in sorted(collections.Counter(c["path"] for c in other).items(), key=lambda x: (-x[1], x[0])):
        p(f"  {n:6d}  {path}")
    p("NESTED PATHS IN CODE, by file:")
    for f, n in sorted(collections.Counter(c["file"] for c in nested).items()):
        p(f"  {n:6d}  {f}")
    p("NON-LITERAL FIELD ARGUMENTS IN CODE (NOT MEASURED), by file:")
    for f, n in sorted(collections.Counter(c["file"] for c in code if c["argument"] != "literal").items()):
        p(f"  {n:6d}  {f}")


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--repo", default=os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    ap.add_argument("--schemas", default=None)
    ap.add_argument("--json", default=None, help="also write every call as JSON here")
    a = ap.parse_args(argv)
    if not os.path.isdir(a.repo):
        print(f"cannot read the repository folder {a.repo}", file=sys.stderr)
        return 2
    schemas = a.schemas or default_schemas(a.repo)
    classes, fields = class_and_field_names(schemas)
    files, calls = scan(a.repo, classes, fields)
    if not files:
        print(f"no .m files under {a.repo}: nothing to measure", file=sys.stderr)
        return 2
    report(a.repo, schemas, classes, files, calls)
    if a.json:
        with open(a.json, "w", encoding="utf-8") as fh:
            json.dump({"files": len(files), "schemas": schemas,
                       "classes": None if classes is None else len(classes),
                       "calls": calls}, fh, indent=1)
    return 0


if __name__ == "__main__":
    sys.exit(main())
