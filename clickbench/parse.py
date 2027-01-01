#!/usr/bin/env python3
"""Turns a clone of ClickHouse/ClickBench into rows for clickbench_results.

    parse.py <clone> > results.jsonl

The selection of the files and the conversion are those of upload-history.py in that repository, which
fills clickbench.results on play.clickhouse.com for the history view of the website. They are copied
rather than run from the clone, so that a commit there cannot run code on this machine.
"""
import json
import os
import re
import subprocess
import sys

RESULT_RE = re.compile(r"([^/]+)/results/([^/]+)/([^/]+\.json)$")
SKIP_SYSTEMS = {"hardware", "versions", "gravitons", "random"}
DATE_RE = re.compile(r"\d{4}-\d{2}-\d{2}$")
# storage and hide are in a dozen files and not in the table, as in upload-history.py.
KNOWN_FIELDS = {
    "system", "date", "machine", "cluster_size", "proprietary", "hardware", "tuned", "tags", "comment",
    "load_time", "data_size", "concurrent_qps", "concurrent_error_ratio", "startup_time", "result", "error",
    "storage", "hide"}


def result_files(repo):
    """[(path, blob id)] of the result files in the index, sorted by path."""
    out = subprocess.run(["git", "-C", repo, "ls-files", "-s", "-z"], stdout=subprocess.PIPE, check=True).stdout
    files = []
    for line in out.decode().split("\0"):
        if not line:
            continue
        meta, path = line.split("\t", 1)
        mode, blob, _stage = meta.split()
        match = RESULT_RE.match(path)
        # Symlinks and submodules are not results.
        if match and match.group(1) not in SKIP_SYSTEMS and mode in ("100644", "100755"):
            files.append((path, blob))
    return sorted(files)


def number(value):
    return float(value) if isinstance(value, (int, float)) and not isinstance(value, bool) else None


def make_row(repo, path, blob, unknown):
    """The row of the table for a file, or None if it is not a JSON object."""
    try:
        with open(os.path.join(repo, path), encoding="utf-8") as f:
            data = json.load(f)
    except ValueError as e:
        print(f"Skipping {path}: {e}", file=sys.stderr)
        return None
    if not isinstance(data, dict):
        print(f"Skipping {path}: not an object", file=sys.stderr)
        return None
    unknown.update(data.keys() - KNOWN_FIELDS)

    directory, run, name = RESULT_RE.match(path).groups()
    date = data.get("date") if isinstance(data.get("date"), str) and DATE_RE.match(data.get("date")) else None
    file_date = f"{run[0:4]}-{run[4:6]}-{run[6:8]}" if re.fullmatch(r"\d{8}", run) else date or "1970-01-01"

    def string(key):
        value = data.get(key)
        return "" if value is None else value if isinstance(value, str) else json.dumps(value)

    data_size = data.get("data_size")
    result = data.get("result")
    return {
        "source": path,
        "blob": blob,
        "directory": directory,
        "name": name,
        "file_date": file_date,
        "system": string("system"),
        "date": date or file_date,
        "machine": string("machine"),
        "cluster_size": string("cluster_size"),
        "proprietary": string("proprietary"),
        "hardware": string("hardware"),
        "tuned": string("tuned"),
        "tags": [tag for tag in data.get("tags") or [] if isinstance(tag, str)],
        "comment": string("comment"),
        "load_time": number(data.get("load_time")),
        "data_size": int(data_size) if number(data_size) is not None and data_size >= 0 else None,
        "concurrent_qps": number(data.get("concurrent_qps")),
        "concurrent_error_ratio": number(data.get("concurrent_error_ratio")),
        "startup_time": number(data.get("startup_time")),
        "result": [[number(t) for t in timings] if isinstance(timings, list) else []
                   for timings in result] if isinstance(result, list) else [],
        "error": string("error"),
    }


def main(repo):
    unknown = set()
    for path, blob in result_files(repo):
        row = make_row(repo, path, blob, unknown)
        if row:
            print(json.dumps(row, ensure_ascii=False))
    if unknown:
        print(f"WARNING: fields that the table does not have: {', '.join(sorted(unknown))}", file=sys.stderr)


if __name__ == "__main__":
    main(sys.argv[1])
