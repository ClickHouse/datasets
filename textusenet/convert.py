#!/usr/bin/env python3
"""Parse one hierarchy tarball into bounded TSV batches, handing each to the loader as it fills.

    convert.py <local tar.gz> <hierarchy> <work-dir> <skip-members> <batch-bytes>

INCREMENTAL, BECAUSE THE BIGGEST HIERARCHY DOES NOT FIT. An earlier version wrote one TSV per
newsgroup and emitted them all once the tar had been read, which meant the whole hierarchy
existed as TSV before a single row was inserted: dk's 8 GB tarball produced 17 GB of TSV, and
`rec` at 408 GB would have wanted roughly 870 GB on top of the tarball itself. This version
writes a fixed-size batch, hands it over, waits for it to be consumed, and reuses the file. Peak
disk is the tarball plus two batches whatever the hierarchy's size.

A BATCH IS NOT A NEWSGROUP, and it cannot be. The spool interleaves a parent group with its
children - `dk/edb/.art1` and `dk/edb/spil/.art1` alternate - so a group is visited, left and
returned to, and there is no point in the stream at which any group can be declared finished
before the tar ends. Trying to make a group the unit is what produced the bug this loader was
born with: a converter that reopened each group's file on every visit reported 8 articles for
dk.edb and delivered 5,041. So batches are cut on a byte budget, articles land in whatever batch
they fall into, and per-group totals are only final at EOF.

THE HANDOVER IS THE ABSENCE OF A FILE. Two slots, batch-0.tsv and batch-1.tsv, used alternately.
After filling one this prints a BATCH line naming it and moves to the other; before reusing a
slot it waits for the loader to delete that file, which is the loader's acknowledgement that the
rows are in the staging table. Two slots rather than one so the parse of the next batch overlaps
the insert of the previous - with a single slot each would idle while the other worked.

Beside each batch goes <slot>.counts, the per-group tallies for THAT BATCH ONLY. The loader
appends them to a durable file after the insert succeeds, so the running total survives a crash
without this process having to checkpoint anything itself. The deltas are what make that work:
a snapshot of every group's running total would have to be rewritten on every batch.

SKIP-MEMBERS IS HOW A RESUME WORKS. gzip cannot be seeked, so resuming means reading the stream
again from the start - but members below the mark are counted and dropped without being parsed,
extracted or written. Every member is counted, including directories and the .db overview files,
so the mark means the same thing on every pass.

ARTICLES ONLY. The `.db` files beside the articles are binary NOV overview indexes - a compact
copy of each article's Subject, From, Date and Message-ID. They are skipped: everything here is
parsed from the articles themselves, so no header is taken on the index's word.

READS A LOCAL FILE THAT HAS ALREADY BEEN SIZE-CHECKED. Reading the tarball straight off
archive.org works until the connection drops, and on this collection it drops often: repeated
UNEXPECTED_EOF_WHILE_READING from both urllib and curl on the same file. The danger is that the
failure is SILENT - a truncated gzip stream ends `tarfile` cleanly rather than raising - so a
half-read hierarchy would look finished. The loader downloads and verifies the byte count first.
"""
import email
import email.utils
import os
import re
import sys
import tarfile
import time
from datetime import timezone

ART = re.compile(r"^(?P<group>.+)/\.art\d+$")


def esc(s):
    if not s:
        return ""
    return (s.replace("\\", "\\\\").replace("\t", " ")
             .replace("\n", "\\n").replace("\r", ""))


def arr(items):
    """A ClickHouse array literal of group names or message ids.

    WHITESPACE IS REMOVED FROM EVERY ELEMENT, and that is not tidying - it is what keeps a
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
    """One article to a TSV line, or None if it is not parseable at all."""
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
        body = "\n".join(str(p) for p in body)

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
    with tarfile.open(tar_path, mode="r|gz") as tar:
        for member in tar:
            members += 1
            if members <= skip:
                continue
            if not member.isfile():
                continue
            m = ART.match(member.name)
            if not m:
                continue                       # .db overview indexes and anything else
            f = tar.extractfile(member)
            if f is None:
                continue
            raw = f.read()
            group = m.group("group").replace("/", ".")
            line, bad = parse(raw, hierarchy, member.name)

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
