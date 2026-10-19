#!/usr/bin/env python3
"""The unpacked UTZOO archive to TSV.

    convert.py <root> <out.tsv> <stats.tsv>

ONE FILE IS ONE ARTICLE, in RFC 1036 form: headers, a blank line, then the body. Parsed with
email.parser for the same reason Enron is - the folding rules are the standard's and hand-rolled
splitting gets References and Newsgroups wrong on the long ones.

THE GROUP COMES FROM THE HEADER, NOT THE PATH. The archive's directory layout is not
consistent: `b127/comp/ai/4268.txt` puts the group straight under the tape, while
`news079f1/b99/news/sysadmin/783.txt` has a volume directory (b99) in between, and the
Scavenged tree is two levels deep again. Deriving the group from the path means encoding three
layout rules and getting `b1.advising` where the group is `advising` - which is exactly what an
earlier version of this did, inventing 25,129 newsgroups where the archive has about 4,100.
The `Newsgroups` header is present on 99.5% of articles and is authoritative; the path is kept
only as provenance, and the tape is still taken from it.

THESE HEADERS ARE FROM 1982. A dozen incompatible news implementations wrote them, the tapes
decayed, and about 2.7% of articles have no parseable Date or no Message-ID. They are kept: an
article with a corrupt header is still an article, and dropping it would quietly shrink the only
surviving record of the period. A zero date marks them, and the stats file counts them so the
ledger can record how many there were.
"""
import email
import email.utils
import os
import sys
from datetime import timezone


def esc(s):
    if not s:
        return ""
    return (s.replace("\\", "\\\\").replace("\t", " ")
             .replace("\n", "\\n").replace("\r", ""))


def arr(items):
    return "[" + ",".join("'" + i.replace("\\", "\\\\").replace("'", "\\'") + "'" for i in items) + "]"


def tape_of(root, full):
    """The tape an article came off. Scavenged material is two levels deep."""
    rel = os.path.relpath(full, root).split(os.sep)
    if not rel:
        return ""
    if rel[0] == "Scavenged" and len(rel) > 2:
        return "/".join(rel[:2])
    return rel[0]


def main():
    root, out_path, stats_path = sys.argv[1], sys.argv[2], sys.argv[3]
    per_tape = {}

    with open(out_path, "w", encoding="utf-8") as out:
        for dirpath, _dirs, files in os.walk(root):
            for fn in files:
                if not fn.endswith(".txt"):
                    continue
                full = os.path.join(dirpath, fn)
                tape = tape_of(root, full)
                st = per_tape.setdefault(tape, [0, 0, 0, 0])  # articles, loaded, undated, no_mid
                st[0] += 1

                try:
                    raw = open(full, "rb").read().decode("utf-8", "replace")
                except OSError:
                    continue
                msg = email.message_from_string(raw)

                mid = (msg.get("Message-ID") or "").strip()
                if not mid:
                    st[3] += 1

                d = msg.get("Date")
                dt = None
                if d:
                    try:
                        dt = email.utils.parsedate_to_datetime(d)
                    except (TypeError, ValueError, OverflowError):
                        dt = None
                if dt is None:
                    st[2] += 1
                    when = "1970-01-01 00:00:00"
                else:
                    dt = dt.astimezone(timezone.utc) if dt.tzinfo else dt.replace(tzinfo=timezone.utc)
                    # A 1980s clock can be anywhere. Keep the article, flag the date as unusable
                    # rather than writing a year the table's DateTime cannot hold.
                    if not (1970 <= dt.year <= 2100):
                        st[2] += 1
                        when = "1970-01-01 00:00:00"
                    else:
                        when = dt.strftime("%Y-%m-%d %H:%M:%S")

                groups = [g.strip() for g in (msg.get("Newsgroups") or "").split(",") if g.strip()]
                # The primary group is the first one the author listed. Empty for the 0.5% of
                # articles whose Newsgroups header did not survive the tape.
                group = groups[0] if groups else ""
                refs = [r.strip() for r in (msg.get("References") or "").split() if r.strip()]

                try:
                    lines = int((msg.get("Lines") or "-1").strip().split()[0])
                except (ValueError, IndexError):
                    lines = -1

                body = msg.get_payload()
                if isinstance(body, list):
                    body = "\n".join(str(p) for p in body)

                out.write("\t".join((
                    esc(group), arr(groups), when,
                    esc(msg.get("From", "")), esc(msg.get("Subject", "")), esc(mid),
                    arr(refs), esc(msg.get("Organization", "")), esc(msg.get("Sender", "")),
                    esc(msg.get("Path", "")), str(lines), esc(body),
                    esc(tape), esc(os.path.relpath(full, root)),
                )) + "\n")
                st[1] += 1

    with open(stats_path, "w", encoding="utf-8") as sf:
        for tape, (articles, loaded, undated, nomid) in sorted(per_tape.items()):
            sf.write("%s\t%d\t%d\t%d\t%d\n" % (tape, articles, loaded, undated, nomid))

    tot = [sum(v[i] for v in per_tape.values()) for i in range(4)]
    sys.stderr.write("tapes=%d articles=%d loaded=%d undated=%d no_message_id=%d\n"
                     % (len(per_tape), tot[0], tot[1], tot[2], tot[3]))


if __name__ == "__main__":
    main()
