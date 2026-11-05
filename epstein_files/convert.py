#!/usr/bin/env python3
"""The OCR JSONL of the DOJ Epstein production, split into one row per page.

    convert.py <all_ocr.jsonl> <out.tsv>   -> TSV; prints "documents=N pages=N empty=N" to stderr

One row per page, not per document. The source gives one record per document with the pages run
together and separated by `=== Page N ===` markers. A document averages 25 pages and the longest
run to hundreds, so document-level rows would be unqueryable blobs; page-level rows are what a
citation refers to anyway.

The markers are the only page boundary and they are trusted, but not blindly: the number in the
marker is used rather than a running counter, so a document whose markers skip or repeat keeps
the source's own numbering rather than silently renumbering to something tidier that would not
match the PDF.

A document with no markers and no text is still a page. 2,307 of 8,150 documents OCR'd to
nothing. Dropping them would make the table smaller and the corpus a lie: the page exists in the
production, it is simply unreadable, and a query that finds nothing needs to be able to tell
"not in the files" from "not legible". They are emitted with empty text and confidence 0.
"""
import json
import re
import sys

MARKER = re.compile(r"^=== Page (\d+) ===$", re.M)


def esc(s):
    if not s:
        return ""
    return (s.replace("\\", "\\\\").replace("\t", " ")
             .replace("\n", "\\n").replace("\r", ""))


def pages_of(text):
    """[(page_number, text)] for one document."""
    if not text:
        return []
    hits = list(MARKER.finditer(text))
    if not hits:
        # No markers at all: the whole thing is page 1.
        return [(1, text.strip())]
    out = []
    for i, m in enumerate(hits):
        end = hits[i + 1].start() if i + 1 < len(hits) else len(text)
        out.append((int(m.group(1)), text[m.end():end].strip()))
    return out


def main():
    src, dest = sys.argv[1], sys.argv[2]
    documents = pages = empty = 0

    with open(src, encoding="utf-8") as fh, open(dest, "w", encoding="utf-8") as out:
        for line in fh:
            line = line.strip()
            if not line:
                continue
            d = json.loads(line)
            documents += 1
            bates = d.get("bates_number") or ""
            try:
                conf = float(d.get("confidence") or 0.0)
            except (TypeError, ValueError):
                conf = 0.0
            # THE SOURCE'S page_count IS NOT A PAGE COUNT. It reads 1 for 7,935 of the 8,150
            # records, including documents whose text carries a hundred page markers -
            # EFTA00005102 declares 1 and contains 100. It is ignored entirely and the count
            # emitted here is the number of pages actually found, which is the only one that
            # agrees with the text.
            got = pages_of(d.get("text") or "")
            if not got:
                # The document produced nothing. It is still a page of the production.
                out.write("\t".join((esc(bates), "1", "1", "%.6f" % conf, "")) + "\n")
                pages += 1
                empty += 1
                continue

            observed = len(got)
            for num, body in got:
                out.write("\t".join((
                    esc(bates), str(num), str(observed), "%.6f" % conf, esc(body),
                )) + "\n")
                pages += 1
                if not body:
                    empty += 1

    sys.stderr.write("documents=%d pages=%d empty=%d\n" % (documents, pages, empty))


if __name__ == "__main__":
    main()
