#!/usr/bin/env python3
"""GRO.data (Göttingen's Dataverse) and GEOROC helpers for the georoc loader.

    grodata.py manifest <doi>...         -> TSV on stdout, one line per file:
                                            doi, title, version, file_id, filename, md5, size, file_doi
    grodata.py download <file_id> <md5> <dest>
                                         -> downloads one datafile, resuming a partial .part,
                                            and keeps it only if its MD5 matches
    grodata.py references <reference_list.csv> <per-file references.jsonl>... > references.jsonl
                                         -> GEOROC's reference list merged with the files' own
                                            References sections, one JSON object per id

Exit status 2 means the server refused us (HTTP 403/429): the caller stops everything.
Only the standard library; run it with `python3 -I`.
"""
import hashlib
import json
import os
import re
import sys
import time
import urllib.error
import urllib.request

BASE = os.environ.get("GRODATA_BASE", "https://data.goettingen-research-online.de")
UA = "ClickHouse-datasets/1.0 (+https://github.com/ClickHouse/datasets)"
# GRO.data answers slowly and drops connections: on 2026-11-29 it refused connections outright for
# an hour, then answered one request in 70 s and timed out the next. Patient retries, long timeouts.
TRIES = int(os.environ.get("GRODATA_TRIES", "8"))
TIMEOUT = int(os.environ.get("GRODATA_TIMEOUT", "300"))


class Blocked(Exception):
    pass


def request(url, headers=None):
    req = urllib.request.Request(url, headers={"User-Agent": UA, **(headers or {})})
    return urllib.request.urlopen(req, timeout=TIMEOUT)


def get_json(url):
    last = None
    for attempt in range(TRIES):
        try:
            with request(url) as r:
                return json.load(r)
        except urllib.error.HTTPError as e:
            if e.code in (403, 429):
                raise Blocked(f"HTTP {e.code} from {url}")
            last = f"HTTP {e.code}"
        except Exception as e:
            last = repr(e)
        time.sleep(min(30 * (attempt + 1), 180))
    raise RuntimeError(f"{url}: {last}")


def manifest(dois):
    for doi in dois:
        d = get_json(f"{BASE}/api/datasets/:persistentId/?persistentId={doi}")["data"]
        v = d["latestVersion"]
        title = next(f["value"] for f in v["metadataBlocks"]["citation"]["fields"] if f["typeName"] == "title")
        version = f"{v['versionNumber']}.{v['versionMinorNumber']}"
        files = v.get("files") or []
        if not files:
            raise RuntimeError(f"{doi}: no files in version {version}")
        for f in files:
            df = f["dataFile"]
            if f.get("restricted"):
                raise RuntimeError(f"{doi}: {df['filename']} is restricted")
            print("\t".join([doi, title, version, str(df["id"]), df["filename"], df["md5"],
                             str(df["filesize"]), df.get("persistentId") or ""]))


def md5_of(path):
    h = hashlib.md5()
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def download(file_id, md5, dest):
    if os.path.exists(dest) and md5_of(dest) == md5:
        return
    part = dest + ".part"
    url = f"{BASE}/api/access/datafile/{file_id}"
    last = None
    for attempt in range(TRIES):
        have = os.path.getsize(part) if os.path.exists(part) else 0
        try:
            with request(url, {"Range": f"bytes={have}-"} if have else None) as r:
                # A server that ignores Range answers 200 with the whole file: start again.
                mode = "ab" if have and r.status == 206 else "wb"
                with open(part, mode) as out:
                    for chunk in iter(lambda: r.read(1 << 20), b""):
                        out.write(chunk)
            if md5_of(part) == md5:
                os.replace(part, dest)
                return
            last = "MD5 mismatch"
            os.remove(part)
        except urllib.error.HTTPError as e:
            if e.code in (403, 429):
                raise Blocked(f"HTTP {e.code} from {url}")
            if e.code == 416:
                os.remove(part)
            last = f"HTTP {e.code}"
        except Exception as e:
            last = repr(e)
        time.sleep(min(30 * (attempt + 1), 180))
    raise RuntimeError(f"{url}: {last}")


def year_of(ref):
    m = re.search(r"\[(\d{4})\]", ref)
    return int(m.group(1)) if m and 1700 <= int(m.group(1)) <= 2100 else None


def doi_of(ref):
    m = re.search(r"doi:\s*(10\.\S+)", ref, re.I)
    return m.group(1).rstrip(".,;") if m else ""


def references(listfile, extra):
    refs = {}
    with open(listfile, "rb") as fh:
        text = fh.read().decode("cp1252", errors="replace")
    for ln in text.splitlines():
        ln = ln.strip().strip('"').strip()
        m = re.match(r"\[(\d+)\]\s*(.+)", ln)
        if m:
            refs[int(m.group(1))] = (m.group(2).strip(), "reference_list.csv")
    if len(refs) < 10000:
        raise SystemExit(f"{listfile}: only {len(refs)} references; the list is not what it used to be")
    for path in extra:
        src = os.path.basename(os.path.dirname(path))
        with open(path) as fh:
            for ln in fh:
                r = json.loads(ln)
                refs.setdefault(r["id"], (r["reference"], src))
    for i in sorted(refs):
        ref, src = refs[i]
        print(json.dumps({"id": i, "reference": ref, "doi": doi_of(ref), "year": year_of(ref),
                          "source": src}, ensure_ascii=False))


def main():
    try:
        cmd = sys.argv[1]
        if cmd == "manifest":
            manifest(sys.argv[2:])
        elif cmd == "download":
            download(*sys.argv[2:5])
        elif cmd == "references":
            references(sys.argv[2], sys.argv[3:])
        else:
            raise SystemExit(__doc__)
    except Blocked as e:
        print(f"blocked: {e}", file=sys.stderr)
        sys.exit(2)
    except Exception as e:
        print(f"failed: {e}", file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
