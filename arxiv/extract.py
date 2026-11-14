#!/usr/bin/env python3
"""Turns one arXiv source tarball into JSONEachRow for datasets.arxiv_text.

An arXiv_src_YYMM_NNN.tar holds one member per paper, named like `2301/2301.00001.gz` (or
`hep-th0101001.gz` for the old scheme). Each of those is itself either:

  * a gzipped single file - usually the .tex, occasionally a PDF the author supplied instead; or
  * a gzipped tar of the whole submission: .tex, .bbl, .sty, figures.

Nothing in the name says which, so the decompressed bytes are sniffed: a tar has "ustar" at
offset 257, a PDF starts with %PDF. Guessing from the extension would misfile both.

Only text-bearing members are stored. Figures are most of the bytes and none of the contents, so
they are listed in `files` and dropped - keeping them would multiply the dataset for no reading
value.

  extract.py <tarball> <s3 key>
"""
import io, json, os, re, sys, tarfile, gzip

TEXT_EXT = {".tex", ".txt", ".bbl", ".bib", ".sty", ".cls", ".ltx", ".latex", ".tikz", ".inc"}
tarball_path, key = sys.argv[1], sys.argv[2]

def is_tar(b):
    return len(b) > 262 and b[257:262] == b"ustar"

def paper_id(name):
    """`2301/2301.00001.gz` -> `2301.00001`; `hep-th0101001.gz` -> `hep-th/0101001`."""
    stem = os.path.basename(name)
    for suf in (".gz", ".tar", ".pdf"):
        if stem.endswith(suf):
            stem = stem[: -len(suf)]
    m = re.match(r"^([a-z-]+(?:\.[A-Z]{2})?)(\d{7})$", stem)
    return f"{m.group(1)}/{m.group(2)}" if m else stem

# ClickHouse refuses a JSON object over 512 MiB ("Size of JSON object at position N is
# extremely large"), and a single row of that size is a bad idea regardless: it defeats
# block-based processing and makes any query that touches the column a memory risk. One
# submission in 3.2 million hits it - 2412.11029, whose ancillary files are 3.33 GB of
# coupled-cluster equations - and it took the whole tarball down with it.
#
# So `source` is clipped and `source_bytes` keeps the true length. Where the two differ, the
# text was cut; everywhere else they are equal, which is almost everywhere. 384 MiB is chosen
# above the largest submission that loaded before this (280 MiB) and below ClickHouse's limit.
MAX_SOURCE = int(os.environ.get("ARXIV_MAX_SOURCE", 384 * 1024 * 1024))

def emit(pid, fmt, files, source, sub_bytes):
    raw = source.encode("utf-8", "replace")
    if len(raw) > MAX_SOURCE:
        print(f"{pid}: source is {len(raw)} bytes, clipped to {MAX_SOURCE}", file=sys.stderr)
        # Cut on a character boundary, not a byte one, or the JSON is not valid UTF-8.
        source = raw[:MAX_SOURCE].decode("utf-8", "ignore")
    sys.stdout.write(json.dumps({
        "id": pid, "version": "", "format": fmt, "files": files,
        "source": source, "source_bytes": len(raw),
        "submission_bytes": sub_bytes, "tarball": key,
    }) + "\n")

with tarfile.open(tarball_path, "r|*") as outer:
    for member in outer:
        if not member.isfile():
            continue
        pid = paper_id(member.name)
        try:
            raw = outer.extractfile(member).read()
        except Exception:
            continue
        sub_bytes = len(raw)
        try:
            body = gzip.decompress(raw)
        except Exception:
            body = raw            # some members are stored uncompressed

        if body[:4] == b"%PDF":
            emit(pid, "pdf-only", [os.path.basename(member.name)], "", sub_bytes)
            continue
        if is_tar(body):
            files, parts = [], []
            try:
                with tarfile.open(fileobj=io.BytesIO(body), mode="r:*") as inner:
                    for f in inner:
                        if not f.isfile():
                            continue
                        files.append(f.name)
                        if os.path.splitext(f.name)[1].lower() in TEXT_EXT:
                            try:
                                parts.append(inner.extractfile(f).read().decode("utf-8", "replace"))
                            except Exception:
                                pass
            except Exception:
                continue
            emit(pid, "latex" if parts else "pdf-only", files, "\n".join(parts), sub_bytes)
            continue
        # A single file: text unless it is obviously not.
        text = body.decode("utf-8", "replace")
        printable = sum(c.isprintable() or c in "\n\t\r" for c in text[:4000])
        fmt = "latex" if printable > len(text[:4000]) * 0.8 else "pdf-only"
        emit(pid, fmt, [os.path.basename(member.name)], text if fmt == "latex" else "", sub_bytes)
