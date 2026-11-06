#!/usr/bin/env python3
"""Parse one hierarchy tarball into bounded TSV batches, handing each to the loader as it fills.

    convert.py <local tar.gz> <hierarchy> <work-dir> <skip-members> <batch-bytes>

Incremental, because the biggest hierarchy does not fit. An earlier version wrote one TSV per
newsgroup and emitted them all once the tar had been read, which meant the whole hierarchy
existed as TSV before a single row was inserted: dk's 8 GB tarball produced 17 GB of TSV, and
`rec` at 408 GB would have wanted roughly 870 GB on top of the tarball itself. This version
writes a fixed-size batch, hands it over, waits for it to be consumed, and reuses the file. Peak
disk is the tarball plus two batches whatever the hierarchy's size.

A batch is not a newsgroup, and it cannot be. The spool interleaves a parent group with its
children - `dk/edb/.art1` and `dk/edb/spil/.art1` alternate - so a group is visited, left and
returned to, and there is no point in the stream at which any group can be declared finished
before the tar ends. Trying to make a group the unit is what produced the bug this loader was
born with: a converter that reopened each group's file on every visit reported 8 articles for
dk.edb and delivered 5,041. So batches are cut on a byte budget, articles land in whatever batch
they fall into, and per-group totals are only final at EOF.

The handover is the absence of a file. Two slots, batch-0.tsv and batch-1.tsv, used alternately.
After filling one this prints a BATCH line naming it and moves to the other; before reusing a
slot it waits for the loader to delete that file, which is the loader's acknowledgement that the
rows are in the staging table. Two slots rather than one so the parse of the next batch overlaps
the insert of the previous - with a single slot each would idle while the other worked.

Beside each batch goes <slot>.counts, the per-group tallies for THAT BATCH ONLY. The loader
appends them to a durable file after the insert succeeds, so the running total survives a crash
without this process having to checkpoint anything itself. The deltas are what make that work:
a snapshot of every group's running total would have to be rewritten on every batch.

Skip-members is how a resume works. gzip cannot be seeked, so resuming means reading the stream
again from the start - but members below the mark are counted and dropped without being parsed,
extracted or written. Every member is counted, including directories and the .db overview files,
so the mark means the same thing on every pass.

ARTICLES ONLY. The `.db` files beside the articles are binary NOV overview indexes - a compact
copy of each article's Subject, From, Date and Message-ID. They are skipped: everything here is
parsed from the articles themselves, so no header is taken on the index's word.

Reads a local file that has already been size-checked. Reading the tarball straight off
archive.org works until the connection drops, and on this collection it drops often: repeated
UNEXPECTED_EOF_WHILE_READING from both urllib and curl on the same file. The danger is that the
failure is silent - a truncated gzip stream ends cleanly rather than raising - so a half-read
hierarchy would look finished. The loader downloads and verifies the byte count first.
"""
import email
import email.utils
import os
import re
import subprocess
import sys
import time
from datetime import timezone
from shutil import which as _which

GZIP = ["pigz", "-dc"] if _which("pigz") else ["gzip", "-dc"]


def tar_members(tar_path):
    """Yield (name, is_regular_file, data) for every member of a gzipped tar, in order.

    The tar is parsed here rather than by `tarfile` for two modest reasons rather than one
    large one. Measured on a 249 MB tarball of 256,312 articles, this takes the whole parse
    from 25.7 s to 20.7 s - about a quarter off, because `tarfile` in streaming mode does
    five buffer-slicing reads per member and these are spools of millions of 2.8 KB files.
    And it puts the decompression on another core, which is what matters when several
    hierarchies are in flight at once.

    It is worth being clear that `tarfile` is not the bottleneck here and never was: most of
    those 20 seconds are `parse()` and writing TSV. Beware one trap if it is ever reinstated
    though - passing `bufsize=1<<20` to `tarfile.open` makes `_Stream` slice a megabyte on
    every read and takes the same parse to 91 s.

    Every member is yielded, files and directories alike, because the resume mark counts them
    all - see "skip-members is how a resume works" above. GNU long-name members and pax
    headers are folded into the member they describe, which is what tarfile does too, so the
    count means the same thing either way.
    """
    proc = subprocess.Popen(GZIP + [tar_path], stdout=subprocess.PIPE, bufsize=0)
    read = proc.stdout.read
    longname = None
    try:
        while True:
            hdr = _read_exact(read, 512)
            if len(hdr) < 512 or hdr[0] == 0:       # short read, or the end-of-archive blocks
                return
            typ = hdr[156:157]
            raw = hdr[124:136].rstrip(b"\0 ")
            size = int(raw, 8) if raw else 0
            data = _read_exact(read, (size + 511) & ~511)[:size]
            if typ == b"L":                          # GNU long name: names the next member
                longname = data.rstrip(b"\0").decode("utf-8", "replace")
                continue
            if typ in (b"x", b"g"):                  # pax extended headers
                continue
            if longname is not None:
                name, longname = longname, None
            else:
                name = hdr[:100].rstrip(b"\0").decode("utf-8", "replace")
                prefix = hdr[345:500].rstrip(b"\0")
                if prefix:
                    name = prefix.decode("utf-8", "replace") + "/" + name
            yield name, typ in (b"0", b"\0"), data
    finally:
        proc.stdout.close()
        rc = proc.wait()
        if rc not in (0, -13):                       # -13 is SIGPIPE from closing early
            raise SystemExit("%s failed on %s (exit %s)" % (GZIP[0], tar_path, rc))


def _read_exact(read, n):
    b = read(n)
    if len(b) < n:
        parts = [b]
        got = len(b)
        while got < n:
            more = read(n - got)
            if not more:
                break
            parts.append(more)
            got += len(more)
        b = b"".join(parts)
    return b


ART = re.compile(r"^(?P<group>.+)/\.art\d+$")


def esc(s):
    if not s:
        return ""
    return (s.replace("\\", "\\\\").replace("\t", " ")
             .replace("\n", "\\n").replace("\r", ""))


def arr(items):
    """A ClickHouse array literal of group names or message ids.

    Whitespace is removed from every element, and that is not tidying - it is what keeps a
    malformed header from splitting a TSV row in half. Headers fold across lines, and a few
    clients fold them in the middle of a token rather than at a comma:

        Newsgroups: alt.politics.greens,...,rec.org.mensa,soc.
        <TAB>retirement,us.military.army

    Splitting that on commas leaves an element holding a literal CR LF TAB, because .strip()
    only reaches the ends. esc() turns a newline into an escape; this never did, so the element
    carried a real newline into the file and one article became two rows. Two of rec's first
    224,037 articles do this. Neither a newsgroup name nor a message id may contain whitespace,
    so joining the pieces back up is also the reading the author meant.
    """
    out = []
    for i in items:
        i = "".join(i.split())
        if i:
            out.append("'" + i.replace("\\", "\\\\").replace("'", "\\'") + "'")
    return "[" + ",".join(out) + "]"


def parse(raw, hierarchy, path):
    """One article to a TSV line, or None if it is not parseable at all.

    Nothing in here is allowed to raise. A spool of twenty years of Usenet contains articles
    built to defeat parsers, and one of them should cost one row rather than a hierarchy: `it`
    staged 40,735,901 rows and then died on a RecursionError, which threw all of them away."""
    try:
        return _parse(raw, hierarchy, path)
    except Exception:
        return None, True


def _parse(raw, hierarchy, path):
    try:
        msg = email.message_from_string(raw.decode("utf-8", "replace"))
    except Exception:
        return None, True

    d = msg.get("Date")
    dt = None
    if d:
        try:
            dt = email.utils.parsedate_to_datetime(d)
        except (TypeError, ValueError, OverflowError):
            dt = None
    undated = False
    if dt is None:
        undated = True
        when = "1970-01-01 00:00:00"
    else:
        dt = dt.astimezone(timezone.utc) if dt.tzinfo else dt.replace(tzinfo=timezone.utc)
        if not (1970 <= dt.year <= 2100):
            undated = True
            when = "1970-01-01 00:00:00"
        else:
            when = dt.strftime("%Y-%m-%d %H:%M:%S")

    groups = [g.strip() for g in (msg.get("Newsgroups") or "").split(",") if g.strip()]
    refs = [r.strip() for r in (msg.get("References") or "").split() if r.strip()]
    try:
        lines = int((msg.get("Lines") or "-1").strip().split()[0])
    except (ValueError, IndexError):
        lines = -1
    body = msg.get_payload()
    if isinstance(body, list):
        # A multipart: str() on each part re-serialises that part's whole subtree, and on a
        # deeply nested one it recurses until Python gives up. Falling back to the raw body
        # keeps such an article instead of losing the hierarchy it is in - it reads slightly
        # differently from the others, boundaries and all, but there are a handful of them.
        try:
            body = "\n".join(str(p) for p in body)
        except RecursionError:
            sep = raw.find(b"\r\n\r\n")
            body = (raw[sep + 4:].replace(b"\r\n", b"\n") if sep >= 0
                    else raw[raw.find(b"\n\n") + 2:]).decode("utf-8", "replace")

    return "\t".join((
        esc(hierarchy), esc(groups[0] if groups else ""), arr(groups), when,
        esc(msg.get("From", "")), esc(msg.get("Subject", "")), esc(msg.get("Message-ID", "")),
        arr(refs), esc(msg.get("Organization", "")), esc(msg.get("Sender", "")),
        esc(msg.get("Path", "")), str(lines), esc(body), esc(path),
    )) + "\n", undated


def main():
    tar_path, hierarchy, outdir = sys.argv[1], sys.argv[2], sys.argv[3]
    skip = int(sys.argv[4]) if len(sys.argv) > 4 else 0
    batch_bytes = int(sys.argv[5]) if len(sys.argv) > 5 else 2 * 1000 * 1000 * 1000

    os.makedirs(outdir, exist_ok=True)
    slots = [os.path.join(outdir, "batch-0.tsv"), os.path.join(outdir, "batch-1.tsv")]
    # A killed run can leave a slot behind; it was never acknowledged, so it is not in the
    # staging table and waiting for the loader to remove it would hang forever.
    for s in slots:
        for p in (s, s + ".counts"):
            if os.path.exists(p):
                os.unlink(p)

    parent = os.getppid()
    state = {"fh": None, "path": None, "lines": 0, "tsv_bytes": 0, "delta": {}, "index": 0}
    tallies = {}
    members = emitted = 0

    def wait_for_slot(path):
        while os.path.exists(path):
            # If the loader died the file is never coming back; without this the parse of a
            # 408 GB tarball would sit here until something noticed.
            if os.getppid() != parent:
                sys.exit("the loader went away; stopping")
            time.sleep(0.1)

    def open_slot():
        state["path"] = slots[state["index"] % 2]
        wait_for_slot(state["path"])
        state["fh"] = open(state["path"], "w", encoding="utf-8")
        state["lines"] = 0
        state["tsv_bytes"] = 0
        state["delta"] = {}

    def close_slot():
        nonlocal emitted
        state["fh"].close()
        state["fh"] = None
        path = state["path"]
        tmp = path + ".counts.tmp"
        with open(tmp, "w", encoding="utf-8") as cf:
            for g, (n, u, b) in sorted(state["delta"].items()):
                cf.write("%s\t%d\t%d\t%d\n" % (g, n, u, b))
        os.replace(tmp, path + ".counts")          # named only once it is complete
        emitted += state["lines"]
        # members is the mark the loader checkpoints: every member up to here is accounted for.
        print("BATCH\t%s\t%d\t%d" % (path, state["lines"], members), flush=True)
        state["index"] += 1

    open_slot()
    for name, is_file, raw in tar_members(tar_path):
        members += 1
        if members <= skip:
            continue
        if not is_file:
            continue
        m = ART.match(name)
        if not m:
            continue                       # .db overview indexes and anything else
        group = m.group("group").replace("/", ".")
        line, bad = parse(raw, hierarchy, name)

        t = tallies.setdefault(group, [0, 0, 0])
        d = state["delta"].setdefault(group, [0, 0, 0])
        if line is None:
            t[1] += 1
            d[1] += 1
            continue
        state["fh"].write(line)
        state["lines"] += 1
        state["tsv_bytes"] += len(line)
        t[0] += 1
        t[2] += len(raw)
        d[0] += 1
        d[2] += len(raw)
        if bad:
            t[1] += 1
            d[1] += 1

        # Cut on the size of the TSV, not of the articles: the TSV is what occupies disk.
        if state["tsv_bytes"] >= batch_bytes:
            close_slot()
            open_slot()

    if state["lines"] or state["delta"]:
        close_slot()
    else:
        state["fh"].close()
        if os.path.exists(state["path"]):
            os.unlink(state["path"])

    print("DONE\t%d\t%d\t%d" % (emitted, members, len(tallies)), flush=True)
    sys.stderr.write("groups=%d articles=%d\n" % (len(tallies), emitted))


if __name__ == "__main__":
    main()
