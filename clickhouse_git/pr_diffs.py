#!/usr/bin/env python3
"""Per-file and per-line diff of pull requests, as GitHub shows it on the "Files changed" tab, and
their commits.

Reads tab-separated lines from stdin:

    number  head_sha  merge_commit  base_ref  base

where `base` is a revision of the branch the pull request is compared against: the first parent of
its merge commit for a merged one, the tip of its base branch otherwise. The diff is the three-dot
one GitHub shows - from the merge base of `base` and the head to the head - so commits that reached
the base branch after the pull request was opened do not count, and merging the base branch into
the pull request does not inflate it.

Writes one row per changed file to `--rows`:

    number  head_sha  head_time  merge_base  merge_commit  base_ref  change_type  path  old_path  binary  lines_added  lines_deleted

with `--lines`, one row per changed line of that diff, as clickhouse-git-import writes them (no
blame columns):

    number  head_sha  merge_commit  base_ref  change_type  path  old_path  sign  line_number_old
    line_number_new  hunk_num  hunk_start_line_number_old  hunk_start_line_number_new
    hunk_lines_added  hunk_lines_deleted  hunk_context  line  indent  line_type

with `--commits`, one row per commit of the head that the base does not have (what GitHub lists
as the pull request's commits), merges left out as clickhouse-git-import leaves them out:

    number  head_sha  merge_commit  base_ref  hash  author  time  message  files_added
    files_deleted  files_renamed  files_modified  lines_added  lines_deleted  hunks_added
    hunks_removed  hunks_changed

and one line per pull request to `--done` once all of its rows are written (flushed), so an
interrupted run resumes where it stopped:

    number  head_sha  merge_commit  base_ref  status  files  commits  unix_time

status is `ok`, `no base` (an empty `base`, or a head with no history in common with it) or `error: ...`. A pull
request whose diff could not be computed is written to --done with its error and no rows; the
caller decides whether to retry it.
"""

import argparse
import re
import shutil
import subprocess
import sys
import tempfile
import threading
import time
from concurrent.futures import ThreadPoolExecutor

CHANGE = {"A": "Add", "D": "Delete", "M": "Modify", "R": "Rename", "C": "Copy", "T": "Type"}
HUNK = re.compile(r"^@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))? @@ ?(.*)$")
COMMIT_MARK = "\x01commit\x01"
DIFF_OPTIONS = ["-M", "--no-ext-diff", "--no-textconv", "--ignore-submodules=none", "--no-color"]


def git(repo, *args):
    return subprocess.run(["git", "-C", repo, *args], check=True, capture_output=True).stdout


def git_lines(repo, *args):
    """Streams the output of git line by line (decoded, without the newline): a diff can be
    gigabytes, and eight of them are read at once."""
    # stderr to a file, not a pipe: git blocks once a pipe nobody reads is full.
    with tempfile.TemporaryFile() as err:
        p = subprocess.Popen(["git", "-C", repo, *args], stdout=subprocess.PIPE, stderr=err)
        try:
            for raw in p.stdout:
                yield raw.decode("utf-8", "surrogateescape").rstrip("\n")
            if p.wait() != 0:
                err.seek(0)
                raise subprocess.CalledProcessError(p.returncode, args, stderr=err.read())
        finally:
            # A parse error stops reading halfway: the child must not be left behind.
            if p.poll() is None:
                p.kill()
                p.wait()
            p.stdout.close()


def unix_time(t):
    """A unix time as ClickHouse reads one in TSV: exactly ten digits. Git prints a commit dated
    1970-01-01 as "0" (there is one, in pull request 141171), which does not parse; a date before
    1970 or after 2286 is clamped to what DateTime holds."""
    return f"{min(max(int(t), 0), 4294967295):010d}"


def clean(s):
    # The output is TSV: a tab, newline or backslash in a value would break the row.
    return s.replace("\\", "\\\\").replace("\t", "\\t").replace("\n", "\\n").replace("\r", "\\r")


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


def line_info(text):
    """clickhouse-git-import's LineChange::setLineInfo: the indent (a tab counts 4), the line without
    it, and a rough type for C++."""
    indent, pos = 0, 0
    while pos < len(text) and text[pos] in " \t":
        indent += 4 if text[pos] == "\t" else 1
        pos += 1
    line = text[pos:]
    if not line:
        kind = "Empty"
    elif len(line) >= 2 and (line[0] == "/" and line[1] in "/*" or line[:2] == "* " or line[:2] == "# "):
        kind = "Comment"
    elif any(c.isascii() and c.isalnum() for c in line):
        kind = "Code"
    else:
        kind = "Punct"
    return min(indent, 255), line, kind


def patch_files(lines):
    """Walks a `git diff -p -U0` / `git log -p -U0` patch. For every file yields
    ("file", None), then ("hunk", (old_start, old_count, new_start, new_count, context)) and
    ("line", (sign, text)) for its hunks. Inside a hunk exactly the announced number of lines is
    read, so a changed line that itself starts with "diff --git" or "+++" is still a line.
    Lines that are not part of a file (a commit header in `git log`) are yielded as ("other", line).
    """
    old_left = new_left = 0
    for l in lines:
        if old_left or new_left:
            if l.startswith("-"):
                old_left -= 1
                yield "line", (-1, l[1:])
            elif l.startswith("+"):
                new_left -= 1
                yield "line", (1, l[1:])
            # "\ No newline at end of file" belongs to the hunk and counts for neither side.
            continue
        if l.startswith("diff --git "):
            yield "file", None
        elif l.startswith("@@ "):
            m = HUNK.match(l)
            if not m:
                raise RuntimeError(f"unparsable hunk header: {l[:200]}")
            old_start, old_count, new_start, new_count, context = m.groups()
            old_left = 1 if old_count is None else int(old_count)
            new_left = 1 if new_count is None else int(new_count)
            yield "hunk", (int(old_start), old_left, int(new_start), new_left, context)
        else:
            yield "other", l


def change_blocks(lines):
    """Walks a `git diff -p` patch with context. For every file yields ("file", None), then each
    contiguous run of changed lines as ("block", (old_start, old_count, new_start, new_count,
    context, [(sign, text), ...])) - the hunks `-U0` would have produced, with the start lines it
    reports (for a run that only adds, the old line before it; for one that only removes, the new
    line before it). With `-U0` itself git aligns some changes differently, and its counts stop
    matching --numstat and GitHub."""
    old_left = new_left = 0
    old_no = new_no = 0
    context = ""
    run = []

    def block():
        removed = sum(1 for sign, _ in run if sign < 0)
        added = len(run) - removed
        first_old = old_no - removed
        first_new = new_no - added
        return ("block", (first_old if removed else first_old - 1, removed,
                          first_new if added else first_new - 1, added, context, run))

    for l in lines:
        if old_left or new_left:
            if l.startswith("-"):
                run.append((-1, l[1:]))
                old_left -= 1
                old_no += 1
            elif l.startswith("+"):
                run.append((1, l[1:]))
                new_left -= 1
                new_no += 1
            elif l.startswith(" ") or l == "":
                if run:
                    yield block()
                    run = []
                old_left -= 1
                new_left -= 1
                old_no += 1
                new_no += 1
            # "\ No newline at end of file" belongs to the hunk and counts for neither side.
            if not (old_left or new_left) and run:
                yield block()
                run = []
            continue
        if l.startswith("diff --git "):
            yield "file", None
        elif l.startswith("@@ "):
            m = HUNK.match(l)
            if not m:
                raise RuntimeError(f"unparsable hunk header: {l[:200]}")
            old_start, old_count, new_start, new_count, context = m.groups()
            old_left = 1 if old_count is None else int(old_count)
            new_left = 1 if new_count is None else int(new_count)
            # A count of 0 means the start is the line before; otherwise the start is the first line.
            old_no = int(old_start) + (1 if old_left == 0 else 0)
            new_no = int(new_start) + (1 if new_left == 0 else 0)
            run = []


def write_blocks(blocks, key, change, path, old, out):
    """Writes the line rows of one file's change blocks; returns how many."""
    hunk_num = n = 0
    for old_start, old_count, new_start, new_count, context, run in blocks:
        # As clickhouse-git-import: a hunk that removes everything starts at new line 1.
        new_start = new_start or 1
        hunk_num += 1
        old_no, new_no = old_start, new_start
        hunk = "\t".join(map(str, (hunk_num, old_start, new_start, new_count, old_count))) + "\t" + clean(context)
        for sign, text in run:
            indent, line, kind = line_info(text)
            out.write(f"{key}\t{change}\t{path}\t{old}\t{sign}\t{old_no}\t{new_no}\t{hunk}\t{clean(line)}\t{indent}\t{kind}\n")
            if sign < 0:
                old_no += 1
            else:
                new_no += 1
            n += 1
    return n


def write_lines(repo, merge_base, head, files, key, out):
    """The changed lines of the pull request's diff. The files come in the order of `--raw`, which
    is the order of the patch; each patch file is matched to its entry by position.

    A type change (a symlink that became a regular file) is two patch sections, the whole old side
    deleted and the whole new side added, while --numstat and GitHub count the difference of the
    contents - 0 and 0 for a symlink replaced by a file holding its target. Its lines come from a
    diff of the two blobs instead, and only when the counts say the contents differ."""
    index, n = -1, 0
    second_half = False
    blocks = []

    def flush():
        nonlocal n
        if index < 0:
            return
        change, path, old, _, added, deleted = files[index]
        if change == "Type":
            if not (added or deleted):
                return
            source = old or path
            blocks[:] = [v for what, v in change_blocks(git_lines(
                repo, "diff", "-p", *DIFF_OPTIONS, f"{merge_base}:{source}", f"{head}:{path}")) if what == "block"]
        n += write_blocks(blocks, key, change, clean(path), clean(old), out)

    for what, value in change_blocks(git_lines(repo, "diff", "-p", *DIFF_OPTIONS, merge_base, head)):
        if what == "file":
            if index >= 0 and files[index][0] == "Type" and not second_half:
                second_half = True
                continue
            flush()
            second_half = False
            blocks = []
            index += 1
            if index >= len(files):
                raise RuntimeError(f"the patch has more files than the diff ({len(files)})")
            continue
        blocks.append(value)
    flush()
    if index + 1 != len(files):
        raise RuntimeError(f"the patch has {index + 1} files, the diff {len(files)}")
    return n


def write_commits(repo, base, head, key, out):
    """The commits of the head that the base does not have, oldest first, with the statistics
    clickhouse-git-import computes for clickhouse_commits. Not merge_base..head: the robot's
    cherry-pick heads merge the backport base into a branch cut from master, so everything of
    master since the release branched is reachable from the head and not from the merge base -
    60,719 commits for pull request 141171, against its base branch's current tip."""
    fmt = COMMIT_MARK + "%H%x00%ct%x00%aN%x00%s"
    commit = None
    n = 0

    def flush():
        nonlocal n
        if commit:
            h, t, author, subject = commit["header"]
            stats = "\t".join(str(commit[k]) for k in (
                "files_added", "files_deleted", "files_renamed", "files_modified",
                "lines_added", "lines_deleted", "hunks_added", "hunks_removed", "hunks_changed"))
            out.write(f"{key}\t{h}\t{clean(author)}\t{unix_time(t)}\t{clean(subject)}\t{stats}\n")
            n += 1

    lines = git_lines(repo, "log", "--no-merges", "--reverse", "--raw", "-p", "-U0", *DIFF_OPTIONS,
                      f"--format={fmt}", head, "--not", base, "--")
    for what, value in patch_files(lines):
        if what == "other":
            if value.startswith(COMMIT_MARK):
                flush()
                commit = dict.fromkeys((
                    "files_added", "files_deleted", "files_renamed", "files_modified",
                    "lines_added", "lines_deleted", "hunks_added", "hunks_removed", "hunks_changed"), 0)
                commit["header"] = value[len(COMMIT_MARK):].split("\0", 3)
            elif value.startswith(":") and commit is not None:
                status = value.split("\t", 1)[0].split()[-1][:1]
                field = {"A": "files_added", "D": "files_deleted", "R": "files_renamed", "M": "files_modified"}.get(status)
                if field:
                    commit[field] += 1
        elif what == "hunk" and commit is not None:
            _, old_count, _, new_count, _ = value
            commit["hunks_changed" if old_count and new_count else "hunks_removed" if old_count else "hunks_added"] += 1
        elif what == "line" and commit is not None:
            commit["lines_added" if value[0] > 0 else "lines_deleted"] += 1
    flush()
    return n


class NoBase(Exception):
    pass


def diff(repo, number, head, merge_commit, base_ref, base, rows, lines, commits):
    if not base:
        raise NoBase()
    try:
        merge_base = git(repo, "merge-base", base, head).decode().strip()
    except subprocess.CalledProcessError as e:
        # Exit status 1 and nothing on stderr: the head shares no history with the base (an
        # orphan branch; GitHub counts the whole tree, 76,255 files for pull request 114098).
        if e.returncode == 1 and not e.stderr:
            raise NoBase()
        raise
    head_time = unix_time(git(repo, "log", "-1", "--format=%ct", head).decode().strip())
    out = git(repo, "diff", "--raw", "--numstat", "-z", "-M", "--no-ext-diff", "--no-textconv",
              "--ignore-submodules=none", merge_base, head)
    files = parse(out)
    for change, path, old, binary, added, deleted in files:
        rows.write("\t".join([number, head, head_time, merge_base, merge_commit, base_ref,
                              change, clean(path), clean(old), str(binary), str(added), str(deleted)]) + "\n")
    key = f"{number}\t{head}\t{merge_commit}\t{clean(base_ref)}"
    if lines is not None:
        write_lines(repo, merge_base, head, files, key, lines)
    n_commits = write_commits(repo, base, head, key, commits) if commits is not None else 0
    return len(files), n_commits


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--repo", required=True)
    p.add_argument("--rows", required=True)
    p.add_argument("--lines")
    p.add_argument("--commits")
    p.add_argument("--done", required=True)
    p.add_argument("--jobs", type=int, default=8)
    a = p.parse_args()

    # surrogateescape writes back the bytes of a path or line that is not UTF-8, as they were.
    def append(path):
        return open(path, "a", encoding="utf-8", errors="surrogateescape") if path else None

    lock = threading.Lock()
    outputs = [append(a.rows), append(a.lines), append(a.commits)]
    done_f = open(a.done, "a")
    counts = {"ok": 0, "no base": 0, "error": 0}

    def work(line):
        number, head, merge_commit, base_ref, base = line.rstrip("\n").split("\t")
        # Each pull request is written to temporary files first and appended whole, so the shared
        # files never hold part of one, and a diff of millions of lines is not held in memory.
        temps = [tempfile.TemporaryFile("w+", encoding="utf-8", errors="surrogateescape") if f else None
                 for f in outputs]
        try:
            (n, nc), status = diff(a.repo, number, head, merge_commit, base_ref, base, *temps), "ok"
        except NoBase:
            n, nc, status = 0, 0, "no base"
        except subprocess.CalledProcessError as e:
            n, nc, status = 0, 0, "error: " + " ".join((e.stderr or b"").decode(errors="replace").split())[:300]
        except Exception as e:  # noqa: BLE001 - one bad pull request must not stop the rest
            n, nc, status = 0, 0, "error: " + " ".join(str(e).split())[:300]
        with lock:
            for f, t in zip(outputs, temps):
                if f is None:
                    continue
                if status == "ok":
                    t.seek(0)
                    shutil.copyfileobj(t, f)
                    f.flush()
                t.close()
            done_f.write(f"{number}\t{head}\t{merge_commit}\t{base_ref}\t{status}\t{n}\t{nc}\t{int(time.time())}\n")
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
