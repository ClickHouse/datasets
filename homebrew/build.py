#!/usr/bin/env python3
"""Turn Homebrew's JSON API and its two taps into rows.

    build.py --out <dir>

Writes formulae.jsonl, casks.jsonl, analytics.jsonl, files.jsonl, lines.jsonl.

Three sources, all small enough to hold in memory:

  formulae.brew.sh/api/formula.json   8,741 formulae, 32 MB
  formulae.brew.sh/api/cask.json      7,847 casks, 20 MB
  formulae.brew.sh/api/analytics/...  15 files: 5 categories x 30/90/365 days

plus the two tap repositories as tarballs from codeload, 11 MB together, for the Ruby.

The analytics are the reason this dataset is worth more than a recipe dump. Homebrew counts
installs with opt-out telemetry and publishes every number, which no other package manager
here does. Two details that matter when using them:

  - The item key is the formula AS INVOKED. `python@3.12` and `python@3.12 --HEAD` are
    separate rows in the published data; joining to a formula means taking the part before
    the first space, and several invocations can collapse onto one formula.
  - `count` arrives as a STRING with thousands separators - "7,665,480" - which parses as
    zero if fed straight to a UInt64 column.
"""
import argparse
import io
import json
import os
import re
import sys
import tarfile
import urllib.request
import importlib.util

_spec = importlib.util.spec_from_file_location(
    "package_lines",
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib", "package-lines.py"))
package_lines = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(package_lines)

UA = os.environ.get("HOMEBREW_UA", "ClickHouse public datasets (datasets@clickhouse.com)")
API = os.environ.get("HOMEBREW_API", "https://formulae.brew.sh/api")
CODELOAD = os.environ.get("HOMEBREW_CODELOAD", "https://codeload.github.com/Homebrew")
MAX_BYTES = int(os.environ.get("HOMEBREW_MAX_FILE_BYTES", str(1 << 20)))

TAPS = (("homebrew/core", "homebrew-core"), ("homebrew/cask", "homebrew-cask"))
CATEGORIES = ("install", "install-on-request", "cask-install", "build-error", "os-version")
WINDOWS = (30, 90, 365)


def get(url):
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    return urllib.request.urlopen(req, timeout=300)


def get_json(url):
    with get(url) as r:
        return json.load(r)


def count_of(s):
    """"7,665,480" -> 7665480. The published counts are strings with separators."""
    if isinstance(s, (int, float)):
        return int(s)
    return int(re.sub(r"[^0-9]", "", str(s) or "") or 0)


def base_name(item):
    """The formula a published analytics item refers to, dropping its invocation flags."""
    return item.split(" ", 1)[0]


def load_analytics(out):
    """Every category over every window, long form, plus the lookups the two package
    tables need. Returns {(category, window): {formula: count}}."""
    rolled = {}
    with open(os.path.join(out, "analytics.jsonl"), "w", encoding="utf-8") as fh:
        for category in CATEGORIES:
            for window in WINDOWS:
                d = get_json("%s/analytics/%s/%dd.json" % (API, category, window))
                # The key naming the item differs per category: `formula`, `cask`,
                # `os_version`. Take whichever string field is not `count` or `percent`.
                per_formula = {}
                for item in d.get("items", []):
                    key = next((k for k, v in item.items()
                                if k not in ("number", "count", "percent")
                                and isinstance(v, str)), None)
                    if key is None:
                        continue
                    name = item[key]
                    count = count_of(item.get("count"))
                    fh.write(json.dumps({
                        "category": d.get("category", category),
                        "window_days": window,
                        "start_date": d.get("start_date") or "1970-01-01",
                        "end_date": d.get("end_date") or "1970-01-01",
                        "item": name,
                        "count": count,
                        "percent": float(item.get("percent") or 0),
                        "rank": int(item.get("number") or 0),
                    }, ensure_ascii=False) + "\n")
                    # Several invocations of one formula collapse into one total.
                    per_formula[base_name(name)] = per_formula.get(base_name(name), 0) + count
                rolled[(category, window)] = per_formula
                print("  analytics %s/%dd: %d items" % (category, window, len(d.get("items", []))),
                      file=sys.stderr)
    return rolled


def read_tap(tap, repo, files_fh, lines_fh):
    """Every file of a tap tarball. Returns {path: line count}."""
    counts = {}
    with get("%s/%s/tar.gz/refs/heads/main" % (CODELOAD, repo)) as resp:
        # The tarball wraps everything in `<repo>-main/`; Wrapper removes it.
        wrapper = package_lines.Wrapper(1)
        for raw, size, data in package_lines.members(resp, MAX_BYTES, allow_zip=False,
                                                     compression="gz"):
            path = wrapper(raw)
            if not path or path.endswith("/"):
                continue
            row = {"tap": tap, "path": path, "size": int(size),
                   "language": package_lines.language_of(path), "lines": 0, "skipped": ""}
            if data is None:
                row["skipped"] = "too_large"
            elif b"\x00" in data:
                row["skipped"] = "binary"
            else:
                try:
                    text = data.decode("utf-8")
                except UnicodeDecodeError:
                    row["skipped"] = "not_utf8"
                else:
                    parts = text.replace("\r\n", "\n").split("\n")
                    if parts and parts[-1] == "":
                        parts.pop()
                    for i, line in enumerate(parts, 1):
                        lines_fh.write(json.dumps(
                            {"tap": tap, "path": path, "line_number": i, "line": line},
                            ensure_ascii=False, separators=(",", ":")) + "\n")
                    row["lines"] = len(parts)
                    counts[path] = len(parts)
            files_fh.write(json.dumps(row, ensure_ascii=False, separators=(",", ":")) + "\n")
    print("  %s: %d files" % (tap, len(counts)), file=sys.stderr)
    return counts


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True)
    a = ap.parse_args()
    os.makedirs(a.out, exist_ok=True)

    print("fetching analytics", file=sys.stderr)
    rolled = load_analytics(a.out)

    print("reading the taps", file=sys.stderr)
    line_counts = {}
    with open(os.path.join(a.out, "files.jsonl"), "w", encoding="utf-8") as ff, \
         open(os.path.join(a.out, "lines.jsonl"), "w", encoding="utf-8") as lf:
        for tap, repo in TAPS:
            line_counts[tap] = read_tap(tap, repo, ff, lf)

    print("fetching formula.json", file=sys.stderr)
    formulae = get_json("%s/formula.json" % API)
    core = line_counts.get("homebrew/core", {})
    with open(os.path.join(a.out, "formulae.jsonl"), "w", encoding="utf-8") as fh:
        for f in formulae:
            name = f.get("name") or ""
            src = f.get("ruby_source_path") or ""
            versions = f.get("versions") or {}
            urls = (f.get("urls") or {}).get("stable") or {}
            fh.write(json.dumps({
                "name": name,
                "tap": f.get("tap") or "",
                "version": versions.get("stable") or "",
                "revision": int(f.get("revision") or 0),
                "desc": f.get("desc") or "",
                "license": f.get("license") or "",
                "homepage": f.get("homepage") or "",
                "url": urls.get("url") or "",
                "dependencies": f.get("dependencies") or [],
                "build_dependencies": f.get("build_dependencies") or [],
                "test_dependencies": f.get("test_dependencies") or [],
                "uses_from_macos": [d if isinstance(d, str) else list(d)[0]
                                    for d in (f.get("uses_from_macos") or [])],
                "aliases": f.get("aliases") or [],
                "versioned_formulae": f.get("versioned_formulae") or [],
                "keg_only": 1 if f.get("keg_only") else 0,
                "deprecated": 1 if f.get("deprecated") else 0,
                "deprecation_reason": str(f.get("deprecation_reason") or ""),
                "disabled": 1 if f.get("disabled") else 0,
                "ruby_source_path": src,
                "lines": core.get(src, 0),
                "installs_30d": rolled[("install", 30)].get(name, 0),
                "installs_90d": rolled[("install", 90)].get(name, 0),
                "installs_365d": rolled[("install", 365)].get(name, 0),
                "installs_on_request_30d": rolled[("install-on-request", 30)].get(name, 0),
                "installs_on_request_365d": rolled[("install-on-request", 365)].get(name, 0),
                "build_errors_30d": rolled[("build-error", 30)].get(name, 0),
            }, ensure_ascii=False) + "\n")

    print("fetching cask.json", file=sys.stderr)
    casks = get_json("%s/cask.json" % API)
    cask_lines = line_counts.get("homebrew/cask", {})
    with open(os.path.join(a.out, "casks.jsonl"), "w", encoding="utf-8") as fh:
        for c in casks:
            token = c.get("token") or ""
            src = c.get("ruby_source_path") or ""
            dep = c.get("depends_on") or {}
            url = c.get("url")
            fh.write(json.dumps({
                "token": token,
                "tap": c.get("tap") or "",
                "name": [n for n in (c.get("name") or []) if isinstance(n, str)],
                "version": str(c.get("version") or ""),
                "desc": c.get("desc") or "",
                "homepage": c.get("homepage") or "",
                "url": url if isinstance(url, str) else "",
                "depends_on_macos": [str(x) for x in _flatten(dep.get("macos"))],
                "depends_on_cask": [str(x) for x in (dep.get("cask") or [])],
                "depends_on_formula": [str(x) for x in (dep.get("formula") or [])],
                "auto_updates": 1 if c.get("auto_updates") else 0,
                "deprecated": 1 if c.get("deprecated") else 0,
                "deprecation_reason": str(c.get("deprecation_reason") or ""),
                "disabled": 1 if c.get("disabled") else 0,
                "ruby_source_path": src,
                "lines": cask_lines.get(src, 0),
                "installs_30d": rolled[("cask-install", 30)].get(token, 0),
                "installs_90d": rolled[("cask-install", 90)].get(token, 0),
                "installs_365d": rolled[("cask-install", 365)].get(token, 0),
            }, ensure_ascii=False) + "\n")

    print("%d formulae, %d casks" % (len(formulae), len(casks)), file=sys.stderr)


def _flatten(v):
    """depends_on.macos is a list, or a dict of operator -> list, depending on the cask."""
    if v is None:
        return []
    if isinstance(v, list):
        out = []
        for x in v:
            out.extend(_flatten(x))
        return out
    if isinstance(v, dict):
        out = []
        for k, sub in v.items():
            out.extend("%s %s" % (k, s) for s in _flatten(sub))
        return out
    return [v]


if __name__ == "__main__":
    main()
