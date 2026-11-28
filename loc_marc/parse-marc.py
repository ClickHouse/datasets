#!/usr/bin/env python3
"""Turns a gzipped file of MARC 21 records (ISO 2709) into JSONEachRow, one record per line.

    parse-marc.py <format> <collection> <file.utf8.gz> <count file>

<format> is bibliographic, authority or classification and decides which convenience columns are
extracted; every record also carries all of its fields, complete and in order, so nothing the
record says is lost to the choice of columns. The number of records read is written to <count
file> on success, for the loader to compare with what the insert wrote.

No dependency beyond the standard library, and no trust in the record lengths: the leader's
five-digit length cannot describe a record over 99,999 bytes, so records are split on the record
terminator and each field is located by its directory entry, then checked against the field
terminator. A record that fails that check is reported and skipped, never guessed at; the count
file says how many.
"""

import gzip
import json
import re
import sys

RT, FT, SF = b"\x1d", b"\x1e", b"\x1f"


def decode(b):
    return b.decode("utf-8", errors="replace")


def parse(raw):
    """-> (leader, [(tag, ind1, ind2, [(code, value)])]) or None if the record is malformed.

    A control field (tag 00X) has blank indicators and one subfield with an empty code holding
    its whole value."""
    if len(raw) < 25:
        return None
    leader = raw[:24].decode("ascii", errors="replace")
    try:
        base = int(raw[12:17])
    except ValueError:
        return None
    directory = raw[24:base - 1]
    if len(directory) % 12 or raw[base - 1:base] != FT:
        return None
    fields = []
    for i in range(0, len(directory), 12):
        entry = directory[i:i + 12]
        tag = entry[:3].decode("ascii", errors="replace")
        try:
            length, start = int(entry[3:7]), int(entry[7:12])
        except ValueError:
            return None
        data = raw[base + start:base + start + length]
        if not data.endswith(FT):
            return None
        data = data[:-1]
        if tag < "010" and tag.isdigit():
            fields.append((tag, "", "", [("", decode(data))]))
            continue
        ind = decode(data[:2]).ljust(2)
        subfields = [(decode(s[:1]), decode(s[1:])) for s in data[2:].split(SF)[1:]]
        fields.append((tag, ind[0], ind[1], subfields))
    return leader, fields


def first(fields, tags):
    for f in fields:
        if f[0] in tags:
            return f
    return None


def subs(f, codes=None):
    if f is None:
        return []
    return [v for c, v in f[3] if codes is None or c in codes]


def control(fields, tag):
    f = first(fields, (tag,))
    return f[3][0][1] if f else ""


def joined(f, codes, sep=" "):
    return trim(sep.join(v.strip() for v in subs(f, codes)))


TRAILING = re.compile(r"[\s/:;,=.]+$")


def trim(s):
    """Drops the ISBD punctuation MARC leaves at the end of a subfield ('Chicago,' 'title /')
    - but keeps a full stop after an initial or an abbreviation of one letter ('Jr.', 'S.')."""
    s = s.strip()
    if re.search(r"(\b[A-Z]|\bJr|\bSr|\bed|\bco)\.$", s):
        return s
    return TRAILING.sub("", s)


def heading(f):
    """A heading as it is usually written: main part, then subdivisions after ' -- '."""
    if f is None:
        return ""
    main, rest = [], []
    for c, v in f[3]:
        # v x y z are the form, general, chronological and geographic subdivisions. Numeric codes
        # are linkage and source ($0 URI, $2 thesaurus, $6, $8), $w is a control subfield in
        # tracings and $i a relationship phrase - none of them are part of the heading's text.
        if c in "vxyz":
            rest.append(trim(v))
        elif c.isalpha() and c not in "wi":
            main.append(v.strip())
    return " -- ".join([trim(" ".join(main))] + rest) if main else " -- ".join(rest)


def ts(s):
    """005 is yyyymmddhhmmss.f; anything else becomes null rather than a wrong date."""
    if len(s) >= 14 and s[:14].isdigit():
        y = int(s[:4])
        if 1970 <= y <= 2100:
            return f"{s[0:4]}-{s[4:6]}-{s[6:8]} {s[8:10]}:{s[10:12]}:{s[12:14]}"
    return None


def isbn(v):
    m = re.match(r"\s*([0-9Xx-]{10,17})", v)
    return m.group(1).replace("-", "").upper() if m else ""


def bibliographic(leader, fields):
    f008 = control(fields, "008").ljust(40)
    pub = first(fields, ("260",)) or next((f for f in fields if f[0] == "264" and f[2] == "1"), None) \
        or first(fields, ("264",))
    return {
        "lccn": joined(first(fields, ("010",)), "a"),
        "isbn": [x for x in (isbn(v) for f in fields if f[0] == "020" for v in subs(f, "a")) if x],
        "issn": [v.strip() for f in fields if f[0] == "022" for v in subs(f, "a")],
        "oclc": [re.sub(r"^\(OCoLC\)(ocm|ocn|on)?", "", v.strip()) for f in fields if f[0] == "035"
                 for v in subs(f, "a") if v.startswith("(OCoLC)")],
        "title": joined(first(fields, ("245",)), "abnp"),
        "responsibility": joined(first(fields, ("245",)), "c"),
        "author": joined(first(fields, ("100", "110", "111")), "abcdq"),
        "edition": joined(first(fields, ("250",)), "a"),
        "place": joined(pub, "a", "; "),
        "publisher": joined(pub, "b", "; "),
        "date_text": joined(pub, "c"),
        "date_type": f008[6].strip(),
        "date1": f008[7:11].strip(),
        "date2": f008[11:15].strip(),
        "country": f008[15:18].strip(),
        "language": f008[35:38].strip(),
        "extent": " ".join(v.strip() for v in subs(first(fields, ("300",)), "a")).rstrip(" :;+"),
        "lc_call_number": joined(first(fields, ("050",)), "ab"),
        "dewey": joined(first(fields, ("082",)), "a"),
        "subjects": [h for h in (heading(f) for f in fields if f[0].startswith("6")) if h],
        "series": [joined(f, "av") for f in fields if f[0] in ("440", "490", "830")],
    }


HEADING_TYPE = {"100": "personal", "110": "corporate", "111": "meeting", "130": "uniform title",
                "148": "chronological", "150": "topical", "151": "geographic", "155": "genre/form",
                "162": "medium of performance", "180": "general subdivision",
                "181": "geographic subdivision", "182": "chronological subdivision",
                "185": "form subdivision"}


def authority(leader, fields):
    h = next((f for f in fields if f[0].startswith("1")), None)
    return {
        "lccn": joined(first(fields, ("010",)), "a"),
        "heading_tag": h[0] if h else "",
        "heading_type": HEADING_TYPE.get(h[0], "") if h else "",
        "heading": heading(h),
        "see_from": [heading(f) for f in fields if f[0].startswith("4")],
        "see_also": [heading(f) for f in fields if f[0].startswith("5")],
        "sources": [joined(f, "a") for f in fields if f[0] == "670"],
    }


def classification(leader, fields):
    f153 = first(fields, ("153",))
    a, c = subs(f153, "a"), subs(f153, "c")
    number = a[0].strip() if a else ""
    if c:
        number += "-" + c[0].strip()
    return {
        "lccn": joined(first(fields, ("010",)), "a"),
        "class_number": number,
        "caption": joined(f153, "j"),
        "hierarchy": [v.strip() for v in subs(f153, "h")],
    }


EXTRACT = {"bibliographic": bibliographic, "authority": authority, "classification": classification}


def main():
    fmt, collection, path, count_file = sys.argv[1:5]
    extract = EXTRACT[fmt]
    out = sys.stdout
    n = bad = replaced = 0
    pending = b""
    with gzip.open(path, "rb") as f:
        while True:
            chunk = f.read(1 << 24)
            if not chunk:
                break
            pending += chunk
            records = pending.split(RT)
            pending = records.pop()
            for raw in records:
                raw = raw.lstrip(b"\r\n")
                if not raw:
                    continue
                r = parse(raw)
                if r is None:
                    bad += 1
                    print(f"{path}: malformed record {n + bad} skipped: {raw[:40]!r}", file=sys.stderr)
                    continue
                leader, fields = r
                if b"\xef\xbf\xbd" not in raw and any("�" in v for fl in fields for _, v in fl[3]):
                    replaced += 1
                row = {
                    "collection": collection,
                    "control_number": control(fields, "001").strip(),
                    "control_number_identifier": control(fields, "003").strip(),
                    "latest_transaction": ts(control(fields, "005")),
                    "leader": leader,
                    "record_status": leader[5],
                    "record_type": leader[6],
                    "bibliographic_level": leader[7] if fmt == "bibliographic" else "",
                }
                row.update(extract(leader, fields))
                row["fields"] = [[t, i1, i2, [[c, v] for c, v in s]] for t, i1, i2, s in fields]
                out.write(json.dumps(row, ensure_ascii=False))
                out.write("\n")
                n += 1
    if pending.strip(b"\r\n \x00"):
        bad += 1
        print(f"{path}: {len(pending)} bytes after the last record terminator", file=sys.stderr)
    out.flush()
    with open(count_file, "w") as c:
        c.write(f"{n}\t{bad}\t{replaced}\n")


if __name__ == "__main__":
    main()
