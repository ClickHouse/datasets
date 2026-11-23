#!/usr/bin/env python3
"""Turn Hackage's 01-index into one row per package at its newest preferred version.

Three things about this index make a naive read wrong:

1. It is a tar in PUBLICATION ORDER, not a snapshot. `<pkg>/<ver>/<pkg>.cabal` can appear more
   than once for the same version - those are metadata REVISIONS, where a maintainer edited the
   dependency bounds of an already-published release without republishing it. The tarball on
   disk never changes; only the .cabal does. The last occurrence wins, and the count of them is
   worth keeping, because a package on revision 12 is one whose bounds the ecosystem fought over.

2. Versions are PVP, so they are purely numeric dot-separated components and compare as a tuple
   of integers - verified across all 155,949 of them. `1.10` is above `1.9`, which string
   ordering gets backwards.

3. `<pkg>/preferred-versions` deprecates individual versions. It holds a Cabal version RANGE,
   and only the preferred set should be considered for "newest". 1,155 of the 1,437 of them are
   the canonical deprecate-these-exact-versions shape (`<1.0 || >1.0 && <1.1 || >1.1`), but 253
   are general ranges (`>=0.5`, `<1`, parenthesised unions), so this parses the grammar rather
   than pattern-matching the common case. An empty file (29 of them) constrains nothing.

If every version of a package is deprecated the constraint is ignored rather than the package
dropped - that is a maintainer saying "all of this is bad", not "none of this exists", and the
tarballs are still there. Hackage never deletes a release, so unlike RubyGems there is no yank
to model and every package here has something to download.
"""
import argparse
import gzip
import json
import re
import sys
import tarfile
from collections import OrderedDict

VERSION = re.compile(r"\A[0-9]+(\.[0-9]+)*\Z")


def parse_version(s):
    return tuple(int(p) for p in s.split("."))


# --- Cabal version ranges -------------------------------------------------------------------
#
# range  ::= term ('||' term)*
# term   ::= factor ('&&' factor)*
# factor ::= '(' range ')' | '-any' | '-none' | op version
# op     ::= '==' | '>=' | '<=' | '>' | '<' | '^>=' | '=='<v>'.*'
#
# `^>=x.y.z` is "at least x.y.z, below x.(y+1)"; `==x.y.*` is "at least x.y, below x.(y+1)".
# Both are sugar for a bounded interval and are expanded here rather than special-cased later.

TOKEN = re.compile(r"\s*(\|\||&&|\(|\)|\^>=|>=|<=|==|>|<|-any|-none|[0-9]+(?:\.[0-9]+)*\.\*|[0-9]+(?:\.[0-9]+)*)")


class RangeError(Exception):
    pass


def tokenize(s):
    out, i = [], 0
    while i < len(s):
        m = TOKEN.match(s, i)
        if not m:
            if s[i:].strip() == "":
                break
            raise RangeError("cannot tokenize at %r" % s[i:i + 20])
        out.append(m.group(1))
        i = m.end()
    return out


def bump_caret(v):
    """`^>=x.y.z` is `>=x.y.z && <x.(y+1)` - always the SECOND component, however many follow."""
    return (v[0], (v[1] if len(v) > 1 else 0) + 1)


def bump_wildcard(v):
    """`==x.y.*` is `>=x.y && <x.(y+1)` - the LAST component of the prefix that was written."""
    return v[:-1] + (v[-1] + 1,)


class Parser:
    def __init__(self, tokens):
        self.t, self.i = tokens, 0

    def peek(self):
        return self.t[self.i] if self.i < len(self.t) else None

    def next(self):
        tok = self.peek()
        if tok is None:
            raise RangeError("unexpected end of range")
        self.i += 1
        return tok

    def parse(self):
        r = self.range()
        if self.peek() is not None:
            raise RangeError("trailing %r" % self.peek())
        return r

    def range(self):
        terms = [self.term()]
        while self.peek() == "||":
            self.next()
            terms.append(self.term())
        return lambda v: any(t(v) for t in terms)

    def term(self):
        factors = [self.factor()]
        while self.peek() == "&&":
            self.next()
            factors.append(self.factor())
        return lambda v: all(f(v) for f in factors)

    def factor(self):
        tok = self.next()
        if tok == "(":
            r = self.range()
            if self.next() != ")":
                raise RangeError("expected )")
            return r
        if tok == "-any":
            return lambda v: True
        if tok == "-none":
            return lambda v: False
        if tok not in (">=", "<=", "==", ">", "<", "^>="):
            raise RangeError("expected an operator, got %r" % tok)
        arg = self.next()
        if arg.endswith(".*"):
            if tok != "==":
                raise RangeError("wildcard with %r" % tok)
            lo = parse_version(arg[:-2])
            hi = bump_wildcard(lo)
            return lambda v: lo <= v < hi
        ver = parse_version(arg)
        if tok == "^>=":
            hi = bump_caret(ver)
            return lambda v: ver <= v < hi
        return {
            "==": lambda v: v == ver,
            ">=": lambda v: v >= ver,
            "<=": lambda v: v <= ver,
            ">": lambda v: v > ver,
            "<": lambda v: v < ver,
        }[tok]


def preferred_predicate(text):
    """`<pkg> <range>` -> a predicate, or None when it constrains nothing."""
    text = " ".join(text.split())
    if not text:
        return None
    parts = text.split(None, 1)
    if len(parts) < 2 or not parts[1].strip():
        return None
    return Parser(tokenize(parts[1])).parse()


# --- .cabal ---------------------------------------------------------------------------------
#
# Only the flat top-level `field: value` header is read, and only five fields of it. A .cabal
# file is a whole configuration language with conditionals and stanzas, and parsing it properly
# is the job of Cabal itself; the description fields are at the top, before any stanza begins,
# and that part is just an indentation-continued key/value list.

FIELDS = ("synopsis", "license", "author", "maintainer", "category", "homepage")


def cabal_header(text):
    out, key = {}, None
    for raw in text.splitlines():
        if not raw.strip() or raw.lstrip().startswith("--"):
            continue
        if raw[:1].isspace():
            if key and key in out:
                out[key] += " " + raw.strip()
            continue
        m = re.match(r"([A-Za-z0-9-]+)\s*:\s*(.*)", raw)
        if not m:
            key = None
            if re.match(r"\s*(library|executable|test-suite|benchmark|flag|source-repository|common|custom-setup)\b",
                        raw, re.I):
                break
            continue
        key = m.group(1).lower()
        if key in FIELDS:
            out[key] = m.group(2).strip()
        else:
            key = None
    return {f: " ".join(out.get(f, "").split())[:1000] for f in FIELDS}


def scan(path, want_cabal):
    """One walk of the index. `want_cabal(pkg, ver)` says whether to keep that file's text."""
    versions, revisions, prefs, cabals = {}, {}, {}, {}
    tar = tarfile.open(fileobj=gzip.GzipFile(path), mode="r|")
    for member in tar:
        if not member.isfile():
            continue
        parts = member.name.split("/")
        if member.name.endswith("/package.json"):
            continue  # TUF signing metadata, not package metadata
        if member.name.endswith("/preferred-versions") and len(parts) == 2:
            f = tar.extractfile(member)
            prefs[parts[0]] = f.read().decode("utf-8", "replace") if f else ""
        elif len(parts) == 3 and parts[2].endswith(".cabal"):
            pkg, ver = parts[0], parts[1]
            if not VERSION.match(ver):
                print("skipping non-PVP version %s-%s" % (pkg, ver), file=sys.stderr)
                continue
            versions.setdefault(pkg, set()).add(ver)
            revisions[(pkg, ver)] = revisions.get((pkg, ver), 0) + 1
            if want_cabal(pkg, ver):
                f = tar.extractfile(member)
                if f:
                    # Overwrite: the LAST occurrence is the newest metadata revision.
                    cabals[(pkg, ver)] = f.read().decode("utf-8", "replace")
    tar.close()
    return versions, revisions, prefs, cabals


def choose(versions, prefs):
    """The newest preferred version of each package.

    Returns, per package, the version picked, how many versions the preferred range excludes,
    and whether the pick is itself one of the excluded ones. That last case is a package whose
    maintainer deprecated EVERY version - 12 of them. Dropping those would be wrong (the
    tarballs are still served and the code is still real) and so would reporting them as
    having nothing deprecated, so the newest is taken and the row says so.
    """
    chosen, excluded, picked_deprecated, unparsed = {}, {}, {}, 0
    for pkg, vset in versions.items():
        vers = sorted(vset, key=parse_version)
        pred = None
        if pkg in prefs:
            try:
                pred = preferred_predicate(prefs[pkg])
            except RangeError as e:
                print("unparsed preferred-versions for %s: %s" % (pkg, e), file=sys.stderr)
                unparsed += 1
        kept = [v for v in vers if pred(parse_version(v))] if pred is not None else vers
        chosen[pkg] = (kept or vers)[-1]
        excluded[pkg] = len(vers) - len(kept)
        picked_deprecated[pkg] = 0 if kept else 1
    return chosen, excluded, picked_deprecated, unparsed


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("index")
    ap.add_argument("--deprecated", help="packages/deprecated.json")
    ap.add_argument("--rows", required=True)
    ap.add_argument("--manifest", required=True)
    args = ap.parse_args()

    deprecated = {}
    if args.deprecated:
        for d in json.load(open(args.deprecated, encoding="utf-8")):
            deprecated[d["deprecated-package"]] = d.get("in-favour-of") or []

    # Two walks rather than one. Holding every .cabal of every version costs about half a
    # gigabyte for metadata that all but 19,737 of them will never contribute; the index is
    # 32 MB compressed, so reading it twice is cheaper than keeping it.
    versions, revisions, prefs, _ = scan(args.index, lambda p, v: False)
    chosen, excluded, picked_deprecated, unparsed = choose(versions, prefs)
    _, _, _, cabals = scan(args.index, lambda p, v: chosen.get(p) == v)

    rows = open(args.rows, "w", encoding="utf-8")
    man = open(args.manifest, "w", encoding="utf-8")
    for pkg in sorted(versions):
        version = chosen[pkg]
        meta = cabal_header(cabals.get((pkg, version), ""))
        rows.write(json.dumps({
            "name": pkg,
            "version": version,
            "total_versions": len(versions[pkg]),
            "deprecated_versions": excluded[pkg],
            "version_deprecated": picked_deprecated[pkg],
            "revisions": revisions[(pkg, version)],
            "deprecated": 1 if pkg in deprecated else 0,
            "in_favour_of": deprecated.get(pkg, []),
            "synopsis": meta["synopsis"],
            "license": meta["license"],
            "author": meta["author"],
            "maintainer": meta["maintainer"],
            "category": meta["category"],
            "homepage": meta["homepage"],
        }, ensure_ascii=False) + "\n")
        man.write(json.dumps({"name": pkg, "version": version}) + "\n")
    rows.close()
    man.close()
    print("%d packages, %d versions; %d had every version deprecated, %d ranges unparsed"
          % (len(versions), sum(len(v) for v in versions.values()),
             sum(picked_deprecated.values()), unparsed),
          file=sys.stderr)


if __name__ == "__main__":
    main()
