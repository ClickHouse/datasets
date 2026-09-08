#!/usr/bin/env python3
"""Mirror AT Protocol repositories and emit their records as JSONL.

The route is the one the protocol intends, and it needs no directory lookups:

    relay  com.atproto.sync.listHosts   -> every PDS, with its account count
    PDS    com.atproto.sync.listRepos   -> the DIDs that PDS holds
    PDS    com.atproto.sync.getRepo     -> that repository as a CAR file

A CAR is a bag of DAG-CBOR blocks plus a root, and the root is a commit whose `data` points at the
Merkle Search Tree holding `collection/rkey -> record CID`. Walking that tree is what turns the bag
into records; decoding the blocks alone would give the record bodies but lose their keys.

There are ~21 M repositories, so this takes a bounded sample by default. Hosts are visited round-robin
so the sample spans the network rather than one PDS, and each host is asked for at most --per-host
concurrent repositories so that we are a polite guest on a service that owes us nothing.

  car_fetch.py --repos N [--jobs J] [--per-host K] [--manifest FILE] [--seen FILE] > records.jsonl
"""
import argparse, collections, json, os, queue, sys, threading, time
import urllib.error, urllib.request

import libipld

RELAY = "https://relay1.us-east.bsky.network/xrpc"
UA = os.environ.get("BLUESKY_CAR_UA",
                    "ClickHouse datasets project (+https://github.com/ClickHouse/datasets)")


def get(url, timeout=120, binary=False):
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        body = r.read()
    return body if binary else json.loads(body)


def get_retrying(url, attempts=5, binary=False, timeout=120):
    """429 and 5xx get exponential backoff; 4xx that is not 429 is final."""
    last = None
    for i in range(attempts):
        try:
            return get(url, timeout=timeout, binary=binary)
        except urllib.error.HTTPError as e:
            last = e
            if e.code != 429 and 400 <= e.code < 500:
                raise
            time.sleep(min(60, 2 ** i))
        except (urllib.error.URLError, TimeoutError, ConnectionError, OSError) as e:
            last = e
            time.sleep(min(60, 2 ** i))
    raise last


def list_hosts():
    hosts, cursor = [], None
    while True:
        url = f"{RELAY}/com.atproto.sync.listHosts?limit=200" + (f"&cursor={cursor}" if cursor else "")
        d = get_retrying(url)
        page = d.get("hosts") or []
        hosts += [h for h in page if h.get("status") == "active" and h.get("accountCount")]
        cursor = d.get("cursor")
        if not cursor or not page:
            break
    hosts.sort(key=lambda h: -(h.get("accountCount") or 0))
    return hosts


def list_repos(host, cursor=None, limit=1000):
    url = (f"https://{host}/xrpc/com.atproto.sync.listRepos?limit={limit}"
           + (f"&cursor={cursor}" if cursor else ""))
    d = get_retrying(url)
    return [r for r in (d.get("repos") or []) if r.get("active")], d.get("cursor")


def walk(blocks, cid, last=b""):
    """Every leaf of the MST rooted at cid, as (key, record CID), in key order."""
    node = blocks.get(cid)
    if node is None:
        return
    if node.get("l") is not None:
        yield from walk(blocks, node["l"])
    for e in node.get("e", []):
        key = last[: e["p"]] + e["k"]
        last = key
        yield key, e["v"]
        if e.get("t") is not None:
            yield from walk(blocks, e["t"], last)


def jsonable(o):
    """DAG-CBOR decodes CIDs to raw bytes; JSON needs them as the base32 string people recognise."""
    if isinstance(o, bytes):
        try:
            return libipld.encode_cid(o)
        except Exception:
            return o.hex()
    if isinstance(o, dict):
        return {k: jsonable(v) for k, v in o.items()}
    if isinstance(o, list):
        return [jsonable(v) for v in o]
    return o


def extract(did, car):
    """(records, head, rev) from a CAR file's bytes."""
    header, blocks = libipld.decode_car(car)
    roots = header.get("roots") or []
    if not roots:
        raise ValueError("CAR has no root")
    commit = blocks.get(roots[0])
    if not commit or "data" not in commit:
        raise ValueError("root is not a commit")
    out = []
    for key, vcid in walk(blocks, commit["data"]):
        body = blocks.get(vcid)
        if body is None:
            continue                                  # record block absent from a partial CAR
        k = key.decode("utf-8", "replace")
        collection, _, rkey = k.partition("/")
        rec = jsonable(body)
        created = rec.get("createdAt") if isinstance(rec, dict) else None
        out.append({
            "did": did,
            "collection": collection,
            "rkey": rkey,
            "cid": libipld.encode_cid(vcid),
            "created_at": created if isinstance(created, str) else None,
            "record": rec,
        })
    return out, libipld.encode_cid(roots[0]), commit.get("rev") or ""


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--repos", type=int, required=True, help="how many repositories to mirror")
    ap.add_argument("--jobs", type=int, default=8, help="concurrent repository downloads")
    ap.add_argument("--per-host", type=int, default=2, help="concurrent downloads per PDS")
    ap.add_argument("--manifest", required=True, help="JSONL, one line per repository attempted")
    ap.add_argument("--seen", default=None, help="file of DIDs already mirrored, one per line")
    args = ap.parse_args()

    seen = set()
    if args.seen and os.path.exists(args.seen):
        seen = {l.strip() for l in open(args.seen) if l.strip()}
    print(f"{len(seen)} repositories already mirrored", file=sys.stderr, flush=True)

    hosts = list_hosts()
    print(f"{len(hosts)} active hosts, {sum(h['accountCount'] for h in hosts):,} accounts",
          file=sys.stderr, flush=True)

    # Round-robin across hosts so the sample is not one PDS's worth of accounts.
    work = queue.Queue()
    cursors, exhausted, picked = {}, set(), 0
    while picked < args.repos and len(exhausted) < len(hosts):
        for h in hosts:
            if picked >= args.repos:
                break
            host = h["hostname"]
            if host in exhausted:
                continue
            try:
                repos, cursor = list_repos(host, cursors.get(host))
            except Exception as e:
                print(f"listRepos {host}: {e}", file=sys.stderr, flush=True)
                exhausted.add(host)
                continue
            if not repos:
                exhausted.add(host)
                continue
            cursors[host] = cursor
            if not cursor:
                exhausted.add(host)
            for r in repos:
                if picked >= args.repos:
                    break
                if r["did"] in seen:
                    continue
                work.put((host, r["did"]))
                picked += 1
    print(f"{picked} repositories queued", file=sys.stderr, flush=True)

    out_lock, man_lock = threading.Lock(), threading.Lock()
    host_slots = collections.defaultdict(lambda: threading.Semaphore(args.per_host))
    manifest = open(args.manifest, "a", encoding="utf-8")
    done = [0, 0]                                     # ok, failed

    def worker():
        while True:
            try:
                host, did = work.get_nowait()
            except queue.Empty:
                return
            car, err, records, head, rev = None, "", [], "", ""
            with host_slots[host]:
                try:
                    car = get_retrying(
                        f"https://{host}/xrpc/com.atproto.sync.getRepo?did={did}",
                        binary=True, timeout=600)
                    records, head, rev = extract(did, car)
                except Exception as e:
                    err = f"{type(e).__name__}: {e}"[:500]
            if records:
                # One writer at a time: separate processes appending to one pipe interleave once the
                # lines are longer than PIPE_BUF, and records here run to tens of kilobytes.
                blob = "".join(json.dumps(r, ensure_ascii=False, separators=(",", ":")) + "\n"
                               for r in records)
                with out_lock:
                    sys.stdout.write(blob)
            with man_lock:
                manifest.write(json.dumps({
                    "did": did, "pds": host, "rev": rev, "head": head,
                    "car_bytes": len(car) if car else 0, "record_count": len(records),
                    "fetched_at": int(time.time()), "error": err,
                }) + "\n")
                done[1 if err else 0] += 1
                n = done[0] + done[1]
                if n % 200 == 0:
                    print(f"{n}/{picked} repositories ({done[1]} failed)", file=sys.stderr, flush=True)

    threads = [threading.Thread(target=worker, daemon=True) for _ in range(args.jobs)]
    for t in threads:
        t.start()
    for t in threads:
        t.join()
    sys.stdout.flush()
    manifest.close()
    print(f"done: {done[0]} mirrored, {done[1]} failed", file=sys.stderr, flush=True)


if __name__ == "__main__":
    main()
