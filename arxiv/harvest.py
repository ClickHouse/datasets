#!/usr/bin/env python3
"""Harvests arXiv metadata over OAI-PMH and writes JSONEachRow on stdout.

arXiv asks that the corpus not be crawled off the website and points bulk users at OAI-PMH, so
that is what this uses. It is paginated by a resumption token, one page of ~1,000 records at a
time, and arXiv answers 503 with a Retry-After when it wants you to slow down - which is a normal
part of the protocol here, not an error.

The resumption token is printed to stderr as `TOKEN<TAB>...` after each page so the caller can
checkpoint and resume; `--token` picks up from one.

  harvest.py <output dir> [--token <resumption token>] [--pages N]

Output is one closed file per batch, `batch-NNNNN.jsonl`, with the resumption token that *follows*
it written alongside as `batch-NNNNN.token`. The caller inserts a batch and only then adopts its
token, so an interruption loses at most the batch in flight and never advances the checkpoint
past data that was never stored.

Discrete files rather than a stream the caller rotates: renaming a file the writer still holds
open leaves the writer appending to the renamed inode, and deleting it after the insert sends
every later record to a deleted file. That silently discarded everything after the first batch.
"""
import os, re, sys, time, urllib.error, urllib.parse, urllib.request, xml.etree.ElementTree as ET

OAI = "https://export.arxiv.org/oai2"
NS = {"o": "http://www.openarchives.org/OAI/2.0/", "r": "http://arxiv.org/OAI/arXivRaw/"}
UA = "ClickHouse-datasets/1.0 (+https://github.com/ClickHouse/datasets; milovidov@clickhouse.com)"

args = sys.argv[1:]
outdir = args[0] if args and not args[0].startswith("--") else "."
token = args[args.index("--token") + 1] if "--token" in args else None
max_pages = int(args[args.index("--pages") + 1]) if "--pages" in args else 0
BATCH_PAGES = 10          # ~13,000 records a file: big enough for one part, small to redo
batch_no, buf = 0, []

def flush(tok):
    """Write the batch and its following token, both closed before the caller can see them."""
    global batch_no, buf
    if not buf:
        return
    batch_no += 1
    stem = os.path.join(outdir, f"batch-{batch_no:05d}")
    with open(stem + ".jsonl.part", "w") as f:
        f.write("".join(buf))
    with open(stem + ".token", "w") as f:
        f.write(tok or "")
    os.replace(stem + ".jsonl.part", stem + ".jsonl")   # appears complete or not at all
    buf = []
    print(f"BATCH\t{stem}.jsonl", file=sys.stderr, flush=True)

def fetch(url):
    """One OAI request. 503 + Retry-After is arXiv asking for patience, so wait exactly that long
    and try again rather than backing off blindly or giving up."""
    for attempt in range(8):
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": UA}),
                                        timeout=180) as r:
                return r.read()
        except urllib.error.HTTPError as e:
            if e.code == 503:
                wait = int(e.headers.get("Retry-After", 20))
                print(f"503, waiting {wait}s", file=sys.stderr)
                time.sleep(wait + 1)
                continue
            raise
        except Exception:
            if attempt == 7:
                raise
            time.sleep(5 * (attempt + 1))
    raise SystemExit("gave up after 8 attempts")

def text(el, tag):
    f = el.find(f"r:{tag}", NS)
    return (f.text or "").strip() if f is not None else ""

def jesc(s):
    import json
    return json.dumps(s)

page = 0
while True:
    if token:
        url = f"{OAI}?verb=ListRecords&resumptionToken={urllib.parse.quote(token)}"
    else:
        # ARXIV_FROM makes the daily update incremental: OAI-PMH filters by datestamp, so an
        # update asks for a few thousand changed records instead of all 2.8 million.
        frm = os.environ.get("ARXIV_FROM", "")
        url = f"{OAI}?verb=ListRecords&metadataPrefix=arXivRaw" + (f"&from={frm}" if frm else "")
    root = ET.fromstring(fetch(url))
    import json
    for rec in root.iter(f"{{{NS['o']}}}record"):
        hdr = rec.find("o:header", NS)
        meta = rec.find(".//r:arXivRaw", NS)
        if meta is None:            # deleted records carry a header and no metadata
            continue
        datestamp = (hdr.findtext("o:datestamp", "", NS) or "").strip()
        cats = (text(meta, "categories") or "").split()
        vers = []
        for v in meta.findall("r:version", NS):
            d = (v.findtext("r:date", "", NS) or "").strip()
            # "Tue, 21 Oct 1997 23:28:38 GMT" -> something ClickHouse parses
            m = re.match(r"\w+,\s*(\d+)\s+(\w+)\s+(\d{4})\s+([\d:]+)", d)
            if m:
                mon = ["Jan","Feb","Mar","Apr","May","Jun","Jul","Aug","Sep","Oct","Nov","Dec"].index(m.group(2)) + 1
                d = f"{m.group(3)}-{mon:02d}-{int(m.group(1)):02d} {m.group(4)}"
            else:
                d = "1970-01-01 00:00:00"
            vers.append({"version": v.get("version", ""), "date": d,
                         "size": (v.findtext("r:size", "", NS) or "").strip()})
        row = {
            "id": text(meta, "id"),
            "title": " ".join(text(meta, "title").split()),
            "abstract": " ".join(text(meta, "abstract").split()),
            "authors": " ".join(text(meta, "authors").split()),
            "submitter": text(meta, "submitter"),
            "categories": cats,
            "primary_category": cats[0] if cats else "",
            "comments": " ".join(text(meta, "comments").split()),
            "journal_ref": " ".join(text(meta, "journal-ref").split()),
            "doi": text(meta, "doi"),
            "report_no": text(meta, "report-no"),
            "license": text(meta, "license"),
            "acm_class": text(meta, "acm-class"),
            "msc_class": text(meta, "msc-class"),
            "versions": vers,
            # min and max rather than first and last: a handful of papers list a v2 dated
            # before their v1 (math/9712227 has v1 on 1997-12-04 and v2 on 1997-07-30), so
            # positional order is not chronological order.
            "created": min(v["date"] for v in vers)[:10] if vers else "1970-01-01",
            "updated": max(v["date"] for v in vers)[:10] if vers else "1970-01-01",
            "datestamp": datestamp or "1970-01-01",
        }
        buf.append(json.dumps(row) + "\n")
    page += 1
    rt = root.find(".//o:resumptionToken", NS)
    token = (rt.text or "").strip() if rt is not None else ""
    if page % BATCH_PAGES == 0 or not token:
        flush(token)
    if not token or (max_pages and page >= max_pages):
        flush(token)
        break
    # arXiv documents "bursts at 4 requests per second with a 1 second sleep"; one page is far
    # more than one request's worth of work for them, so this is deliberately slower than allowed.
    time.sleep(3)
