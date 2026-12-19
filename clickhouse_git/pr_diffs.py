#!/usr/bin/env python3
"""Per-file diff of pull requests, as GitHub shows it on the "Files changed" tab.

Reads tab-separated lines from stdin:

    number  head_sha  merge_commit  base_ref  base

where `base` is a revision of the branch the pull request is compared against: the first parent of
its merge commit for a merged one, the tip of its base branch otherwise. The diff is the three-dot
one GitHub shows - from the merge base of `base` and the head to the head - so commits that reached
the base branch after the pull request was opened do not count, and merging the base branch into
the pull request does not inflate it.

Writes one row per changed file to `--rows`:

    number  head_sha  head_time  merge_base  merge_commit  base_ref  change_type  path  old_path  binary  lines_added  lines_deleted

and one line per pull request to `--done` once all of its rows are written (flushed), so an
interrupted run resumes where it stopped:

    number  head_sha  merge_commit  base_ref  status  files

status is `ok`, `no base` (an empty `base`: nothing to compare against) or `error: ...`. A pull request whose diff could not be computed is written to
--done with its error and no rows; the caller decides whether to retry it.
"""

import argparse
import subprocess
import sys
import threading
from concurrent.futures import ThreadPoolExecutor

CHANGE = {"A": "Add", "D": "Delete", "M": "Modify", "R": "Rename", "C": "Copy", "T": "Type"}


def git(repo, *args):
    return subprocess.run(["git", "-C", repo, *args], check=True, capture_output=True).stdout


def clean(s):
    # The output is TSV: a tab, newline or backslash in a path would break the row.
    return s.replace("\\", "\\\\").replace("\t", "\\t").replace("\n", "\\n")


def parse(out):
    """`git diff --raw --numstat -z` -> [(change_type, path, old_path, binary, added, deleted)]."""
    tokens = out.decode("utf-8", "surrogateescape").split("\0")
    raw, num, i = [], [], 0
    while i < len(tokens):
        t = tokens[i]
        if t == "":
            i += 1
            continue
        if t.startswith(":"):
            status = t.split()[-1]
            if status[0] in "RC":
                raw.append((CHANGE[status[0]], tokens[i + 2], tokens[i + 1]))
                i += 3
            else:
                # An unmerged or unknown status cannot occur between two commits; keep the letter.
                raw.append((CHANGE.get(status[0], "Modify"), tokens[i + 1], ""))
                i += 2
        else:
            added, deleted, path = t.split("\t", 2)
            if path == "":  # a rename: the two paths follow
                i += 2
            num.append((added, deleted))
            i += 1
    if len(raw) != len(num):
        raise RuntimeError(f"raw/numstat mismatch: {len(raw)} vs {len(num)}")
    result = []
    for (change, path, old), (added, deleted) in zip(raw, num):
        binary = added == "-"
        result.append((change, path, old, int(binary), 0 if binary else int(added), 0 if binary else int(deleted)))
    return result


class NoBase(Exception):
    pass


def diff(repo, number, head, merge_commit, base_ref, base):
    if not base:
        raise NoBase()
    merge_base = git(repo, "merge-base", base, head).decode().strip()
    head_time = git(repo, "log", "-1", "--format=%ct", head).decode().strip()
    out = git(repo, "diff", "--raw", "--numstat", "-z", "-M", "--no-ext-diff", "--no-textconv",
              "--ignore-submodules=none", merge_base, head)
    files = parse(out)
    rows = "".join(
        "\t".join([number, head, head_time, merge_base, merge_commit, base_ref,
                   change, clean(path), clean(old), str(binary), str(added), str(deleted)]) + "\n"
        for change, path, old, binary, added, deleted in files)
    return rows, len(files)


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--repo", required=True)
    p.add_argument("--rows", required=True)
    p.add_argument("--done", required=True)
    p.add_argument("--jobs", type=int, default=8)
    a = p.parse_args()

    lock = threading.Lock()
    rows_f = open(a.rows, "a")
    done_f = open(a.done, "a")
    counts = {"ok": 0, "no base": 0, "error": 0}

    def work(line):
        number, head, merge_commit, base_ref, base = line.rstrip("\n").split("\t")
        try:
            rows, n = diff(a.repo, number, head, merge_commit, base_ref, base)
            status = "ok"
        except NoBase:
            rows, n = "", 0
            status = "no base"
        except subprocess.CalledProcessError as e:
            rows, n = "", 0
            status = "error: " + " ".join(e.stderr.decode(errors="replace").split())[:300]
        except Exception as e:  # noqa: BLE001 - one bad pull request must not stop the rest
            rows, n = "", 0
            status = "error: " + " ".join(str(e).split())[:300]
        with lock:
            rows_f.write(rows)
            rows_f.flush()
            done_f.write(f"{number}\t{head}\t{merge_commit}\t{base_ref}\t{status}\t{n}\n")
            done_f.flush()
            counts[status if status in counts else "error"] += 1
            total = sum(counts.values())
            if total % 5000 == 0:
                print(f"{total} pull requests diffed ({counts['error']} errors)", file=sys.stderr, flush=True)

    with ThreadPoolExecutor(a.jobs) as pool:
        for _ in pool.map(work, sys.stdin):
            pass
    print(f"{counts['ok']} pull requests diffed, {counts['no base']} without a base, {counts['error']} errors", file=sys.stderr)


if __name__ == "__main__":
    main()
