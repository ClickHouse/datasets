#!/usr/bin/env python3
"""The Enron maildir tarball to TSV.

    convert.py <tar.gz> <out.tsv>        -> writes TSV, prints "files=<n> failures=<n>" to stderr

ONE PASS OVER THE TAR. 517,401 message files in 423 MB compressed; extracting them to the
filesystem first would be half a million inodes and several gigabytes for no reason, so the
archive is streamed and each member parsed as it goes.

PARSED WITH email.parser, NOT BY HAND. These are RFC 822 messages written by a 1999 Lotus Notes
export, and the headers wrap across lines in the way the standard allows and ad-hoc parsing
always gets wrong - a To: list of eight people is four physical lines. The standard library
knows the folding rules.

THE DATE HEADER CARRIES A TIMEZONE AND IT MATTERS. Enron ran on US Central and Pacific time and
the corpus spans two daylight-saving transitions a year, so the offsets are real and varied.
Every timestamp is converted to UTC; a message whose date cannot be parsed is dropped rather
than filed at the epoch, and counted as a failure.

THE BODY IS KEPT VERBATIM, including the quoted replies, the forwarded chains and the signature
blocks. Stripping them is an analysis decision and this is the corpus, not an analysis of it.
"""
import email
import email.utils
import re
import sys
import tarfile
from datetime import timezone

# maildir/<employee>/<folder...>/<n>.
PATH = re.compile(r"^maildir/([^/]+)/(.+)/(\d+\.?)$")


def esc(s):
    if not s:
        return ""
    return (s.replace("\\", "\\\\").replace("\t", " ")
             .replace("\n", "\\n").replace("\r", ""))


def addresses(msg, header):
    """The addresses in a header, as a ClickHouse array literal.

    getall because a message can carry the header twice, and email.utils does the comma and
    quoting rules - 'Smith, John <j@x>' is one address with a comma in it, not two.
    """
    out = []
    for raw in msg.get_all(header, []):
        for _name, addr in email.utils.getaddresses([raw]):
            addr = addr.strip()
            if addr:
                out.append(addr)
    return "[" + ",".join("'" + a.replace("\\", "\\\\").replace("'", "\\'") + "'" for a in out) + "]"


def main():
    tar_path, out_path = sys.argv[1], sys.argv[2]
    files = failures = 0

    with tarfile.open(tar_path, "r|gz") as tar, open(out_path, "w", encoding="utf-8") as out:
        for member in tar:
            if not member.isfile():
                continue
            m = PATH.match(member.name)
            if not m:
                continue
            files += 1
            employee, folder, _ = m.groups()

            fh = tar.extractfile(member)
            if fh is None:
                failures += 1
                continue
            raw = fh.read()

            # The corpus is almost all ASCII with occasional Latin-1 and the odd mojibake.
            # Decoding with replacement keeps the message rather than losing it to one byte.
            try:
                msg = email.message_from_string(raw.decode("utf-8", "replace"))
            except Exception:
                failures += 1
                continue

            date_hdr = msg.get("Date")
            try:
                dt = email.utils.parsedate_to_datetime(date_hdr) if date_hdr else None
            except (TypeError, ValueError):
                dt = None
            if dt is None:
                failures += 1
                continue
            # Naive timestamps in this corpus are local time already expressed with an offset in
            # the vast majority of cases; where the offset is missing, treat it as UTC rather
            # than guessing a zone.
            dt = dt.astimezone(timezone.utc) if dt.tzinfo else dt.replace(tzinfo=timezone.utc)

            # get_payload(decode=False) on a non-multipart message is the body as written. The
            # corpus is plain text throughout - the Content-Type header says us-ascii on
            # essentially every message - so there are no parts to walk.
            body = msg.get_payload()
            if isinstance(body, list):
                body = "\n".join(str(p) for p in body)

            out.write("\t".join((
                esc(employee), esc(folder), esc(member.name),
                esc(msg.get("Message-ID", "")),
                dt.strftime("%Y-%m-%d %H:%M:%S"),
                esc(msg.get("From", "")),
                addresses(msg, "To"), addresses(msg, "Cc"), addresses(msg, "Bcc"),
                esc(msg.get("Subject", "")),
                esc(body),
                esc(msg.get("X-From", "")), esc(msg.get("X-To", "")),
                esc(msg.get("X-cc", "")), esc(msg.get("X-bcc", "")),
                esc(msg.get("X-Folder", "")), esc(msg.get("X-Origin", "")),
                esc(msg.get("X-FileName", "")),
            )) + "\n")

    sys.stderr.write("files=%d failures=%d\n" % (files, failures))


if __name__ == "__main__":
    main()
