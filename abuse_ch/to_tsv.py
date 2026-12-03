"""Converts one abuse.ch export to TSV, checking it against its own header and footer.

Usage: python3 -I to_tsv.py <feodo|sslbl|ja3|yaraify> <input> <output.tsv>

Prints on stdout, tab-separated: records written, the footer's announced count (or "" when the
export has none), and the export's "Last updated" time as YYYY-MM-DD HH:MM:SS (or "").

The three CSV exports share a shape: a block of "#" comment lines with "Last updated: ... UTC",
a header (quoted and uncommented in Feodo Tracker's, a "# " comment in SSLBL's), the rows, and a
last line "# END <n> entries" or "# END (<n>) entries" with no newline after it. The footer's n
is exactly the number of rows (checked 2026-12-03 on all three), so a truncated download fails.

The YARA export is a zip of .yar files. Each rule becomes a row: its name, modifiers, tags, the
file's imports, its meta entries in order, and its text from the rule keyword to its closing brace.
"""
import csv
import io
import json
import re
import sys
import zipfile

HEADERS = {
    "feodo": ["first_seen_utc", "dst_ip", "dst_port", "c2_status", "last_online", "malware"],
    "sslbl": ["Listingdate", "SHA1", "Listingreason"],
    "ja3": ["ja3_md5", "Firstseen", "Lastseen", "Listingreason"],
}


def esc(v):
    return v.replace("\\", "\\\\").replace("\t", "\\t").replace("\n", "\\n").replace("\r", "\\r")


def csv_export(kind, data, out):
    text = data.decode("utf-8")
    lines = text.replace("\r\n", "\n").split("\n")
    updated = ""
    for line in lines:
        m = re.match(r"# Last updated: (\d{4}-\d\d-\d\d \d\d:\d\d:\d\d) UTC", line)
        if m:
            updated = m.group(1)
    if not updated:
        sys.exit("%s: no 'Last updated' line" % kind)
    m = re.fullmatch(r"# END \(?(\d+)\)? entries", lines[-1].strip())
    if not m:
        sys.exit("%s: the last line is not an END footer (truncated?): %r" % (kind, lines[-1][:100]))
    announced = int(m.group(1))
    header, rows = None, []
    for line in lines[:-1]:
        if line == "":
            continue
        if line.startswith("#"):
            cand = line[1:].strip()
            if cand and next(csv.reader([cand])) == HEADERS[kind]:
                header = HEADERS[kind]
            continue
        fields = next(csv.reader([line]))
        if header is None and fields == HEADERS[kind]:
            header = fields
            continue
        if header is None:
            sys.exit("%s: a data line before the header: %r" % (kind, line[:100]))
        if len(fields) != len(header):
            sys.exit("%s: %d fields, expected %d: %r" % (kind, len(fields), len(header), line[:200]))
        rows.append(fields)
    if header is None:
        sys.exit("%s: header not found; expected %s" % (kind, ",".join(HEADERS[kind])))
    if len(rows) != announced:
        sys.exit("%s: %d rows but the footer announces %d" % (kind, len(rows), announced))
    for r in rows:
        out.write("\t".join(esc(v.strip()) for v in r) + "\n")
    return len(rows), str(announced), updated


# A declaration is "rule <name>", optional tags, then "{" (possibly on the next line); requiring the
# brace keeps prose such as "rule was written for ..." in a comment from starting a rule.
RULE_START = re.compile(r"^[ \t]*((?:(?:private|global)[ \t]+)*)rule[ \t]+([A-Za-z_][A-Za-z0-9_]*)[ \t]*(:[^{\n]*)?\s*\{", re.M)
IMPORT = re.compile(r'^[ \t]*import[ \t]+"([^"]+)"', re.M)
META_LINE = re.compile(r'^[ \t]*([A-Za-z_][A-Za-z0-9_]*)[ \t]*=[ \t]*(?:"((?:[^"\\]|\\.)*)"|(-?\d+)|(true|false))[ \t]*$')


def rule_text(src, start, end):
    """The rule from start to the last closing brace before end (the next rule or the end of the
    file). Counting braces does not work: regular expressions in rules carry unescaped quotes and
    braces (Foxveil_Stage1_Zsh_OuterKey_AesCtr.yar, 2026-12-03), and rules in a file follow one
    another, so the last brace before the next rule closes this one."""
    j = src.rfind("}", start, end)
    return None if j < 0 else src[start:j + 1]


def meta_of(text):
    m = re.search(r"\bmeta[ \t]*:(.*?)(?:\n[ \t]*(?:strings|condition)[ \t]*:)", text, re.S)
    if not m:
        return []
    out = []
    for line in m.group(1).split("\n"):
        mm = META_LINE.match(line)
        if mm:
            key, s, num, b = mm.groups()
            val = s if s is not None else (num if num is not None else b)
            if s is not None:
                val = val.replace('\\"', '"').replace("\\\\", "\\")
            out.append((key, val))
    return out


def yara_export(data, out):
    z = zipfile.ZipFile(io.BytesIO(data))
    n = 0
    names = [i.filename for i in z.infolist() if not i.is_dir()]
    if not names:
        sys.exit("yaraify: empty archive")
    for name in sorted(names):
        if not name.endswith(".yar"):
            sys.exit("yaraify: unexpected member %s" % name)
        # Line endings to LF: 297 of the 2,080 rules (2026-12-03) are CRLF, and the meta parser
        # reads line by line. `source` is stored with LF line endings.
        src = z.read(name).decode("utf-8", errors="replace").replace("\r\n", "\n")
        imports = IMPORT.findall(src)
        starts = list(RULE_START.finditer(src))
        # YARAhub takes a licence per submitted file; in a file of several rules, helper rules
        # without meta of their own (12 of 2,080 on 2026-12-03) take the file's licence.
        file_license = (re.findall(r'^[ \t]*yarahub_license[ \t]*=[ \t]*"([^"]*)"', src, re.M) or [""])[0]
        if not starts:
            sys.exit("yaraify: %s has no rule" % name)
        for idx, m in enumerate(starts, 1):
            end = starts[idx].start() if idx < len(starts) else len(src)
            text = rule_text(src, m.start(), end)
            if text is None:
                sys.exit("yaraify: %s rule %s has no closing brace" % (name, m.group(2)))
            text = text.strip("\n")
            mods = m.group(1).split()
            tags = (m.group(3) or ":")[1:].split()
            meta = meta_of(text)
            first = {}
            for k, v in meta:
                first.setdefault(k, v)
            row = [
                m.group(2), name, str(idx),
                json.dumps(mods), json.dumps(tags), json.dumps(imports),
                first.get("author", ""), first.get("date", ""), first.get("description", ""),
                first.get("yarahub_license", file_license), first.get("yarahub_uuid", ""),
                first.get("yarahub_reference_md5", ""), first.get("yarahub_reference_link", ""),
                first.get("yarahub_rule_matching_tlp", ""), first.get("yarahub_rule_sharing_tlp", ""),
                json.dumps([[k, v] for k, v in meta], ensure_ascii=False),
                text,
            ]
            out.write("\t".join(esc(v) for v in row) + "\n")
            n += 1
    return n, "", ""


def main():
    kind, src, dst = sys.argv[1:4]
    data = open(src, "rb").read()
    with open(dst, "w", encoding="utf-8") as out:
        if kind in HEADERS:
            res = csv_export(kind, data, out)
        elif kind == "yaraify":
            res = yara_export(data, out)
        else:
            sys.exit("unknown export %s" % kind)
    print("\t".join(str(x) for x in res))


if __name__ == "__main__":
    main()
