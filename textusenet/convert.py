#!/usr/bin/env python3
"""Stream one hierarchy tarball from the Internet Archive and emit TSV, newsgroup by newsgroup.

    convert.py <local tar.gz> <hierarchy> <out-dir> <done-list>

READS A LOCAL FILE THAT HAS ALREADY BEEN SIZE-CHECKED, and that is a deliberate retreat from
streaming. Reading the tarball straight off archive.org works until the connection drops, and
on this collection it drops often: repeated `UNEXPECTED_EOF_WHILE_READING` from both urllib and
curl while pulling the same file. The danger is that the failure is SILENT - a truncated gzip
stream ends `tarfile` cleanly rather than raising - so a half-read hierarchy would look
finished and its groups would be recorded as complete. The loader now downloads with
`wget --continue`, checks the byte count against the size archive.org states in its item
metadata, and only then parses. A short download is caught before a single row is inserted.

ONE OUTPUT FILE PER NEWSGROUP, written in APPEND mode and announced only once the whole tar has
been read. The spool is a directory tree - `rec/arts/books/.art1234` is article 1234 of
rec.arts.books - so the directory an article sits in is its group.

A GROUP IS NOT CONTIGUOUS IN THE STREAM. `dk/edb/.art1` and `dk/edb/spil/.art1` interleave, so
dk.edb is visited, left, and returned to. An earlier version opened each group's file with "w"
every time it was entered and announced it on the way out, which both truncated earlier work
and raced the loader consuming it: dk.edb reported 8 articles and delivered 5,041. Files are
now opened once in append mode, kept in a small LRU of handles so the descriptor count stays
bounded, and every group is announced exactly once at the end with its true total.

ARTICLES ONLY. Beside the articles the spool keeps `.db` files, which are binary NOV overview
indexes - a compact copy of the Subject, From, Date and Message-ID of every article in the
group. They are skipped: everything here is parsed from the articles themselves, so no header
is taken on the index's word.

A FORWARD-ONLY TAR STREAM CANNOT BE REWOUND, so members must be consumed strictly in order and
each one read exactly once. tarfile raises StreamError on any attempt to do otherwise, which is
the failure this structure exists to avoid.
"""
import collections
import email
import email.utils
import os
import re
import sys
import tarfile
from datetime import timezone

ART = re.compile(r"^(?P<group>.+)/\.art\d+$")


def esc(s):
    if not s:
        return ""
    return (s.replace("\\", "\\\\").replace("\t", " ")
             .replace("\n", "\\n").replace("\r", ""))


def arr(items):
    return "[" + ",".join("'" + i.replace("\\", "\\\\").replace("'", "\\'") + "'" for i in items) + "]"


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
    path, hierarchy, outdir, done_path = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4]
    done = set()
    if os.path.exists(done_path):
        with open(done_path) as fh:
            done = {l.strip() for l in fh if l.strip()}
    os.makedirs(outdir, exist_ok=True)

    # group -> [articles, undated, bytes], and a small LRU of open append handles so a
    # hierarchy with thousands of groups does not need thousands of descriptors.
    stats = {}
    handles = collections.OrderedDict()
    MAX_OPEN = 64
    skipped = set()

    def handle(group):
        fh = handles.get(group)
        if fh is not None:
            handles.move_to_end(group)
            return fh
        while len(handles) >= MAX_OPEN:
            _, old = handles.popitem(last=False)
            old.close()
        fh = open(os.path.join(outdir, group + ".tsv"), "a", encoding="utf-8")
        handles[group] = fh
        return fh

    with tarfile.open(path, mode="r|gz") as tar:
        for member in tar:
            if not member.isfile():
                continue
            m = ART.match(member.name)
            if not m:
                continue                       # .db overview indexes and anything else
            group = m.group("group").replace("/", ".")
            if group in done:
                skipped.add(group)
                continue

            f = tar.extractfile(member)
            if f is None:
                continue
            raw = f.read()
            line, bad = parse(raw, hierarchy, member.name)
            st = stats.setdefault(group, [0, 0, 0])
            if line is None:
                st[1] += 1
                continue
            handle(group).write(line)
            st[0] += 1
            st[2] += len(raw)
            if bad:
                st[1] += 1

    for fh in handles.values():
        fh.close()

    # Announced only now, so every count is final and no file is still being written to.
    for group, (n, undated, nbytes) in sorted(stats.items()):
        if n:
            print("%s\t%d\t%d\t%d" % (group, n, undated, nbytes), flush=True)

    print("__COMPLETE__", flush=True)
    sys.stderr.write("skipped_groups=%d\n" % len(skipped))


if __name__ == "__main__":
    main()
