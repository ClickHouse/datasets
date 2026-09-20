#!/usr/bin/env python3
"""Mirror AT Protocol repositories and emit their records as JSONL.

The route is the one the protocol intends, and it needs no directory lookups:

    relay  com.atproto.sync.listHosts   -> every PDS, with its account count
    PDS    com.atproto.sync.listRepos   -> the DIDs that PDS holds
    PDS    com.atproto.sync.getRepo     -> that repository as a CAR file

A CAR is a bag of DAG-CBOR blocks plus a root, and the root is a commit whose `data` points at the
Merkle Search Tree holding `collection/rkey -> record CID`. Walking that tree is what turns the bag
into records; decoding the blocks alone would give the record bodies but lose their keys.

The network is ~21 M repositories, which is a job measured in days, so this runs in chunks: one
invocation drains `--repos` repositories and returns, leaving its place in `--state` for the next.
Enumeration is round-robin over hosts at page granularity, so the sample always spans the network and
no listRepos page is fetched and then wasted.

  car_fetch.py --repos N --state DIR --manifest FILE [--jobs J] [--per-host K] > records.jsonl

Exit code 3 means every host is exhausted and there is nothing left to mirror.
"""
import argparse, collections, datetime, errno, json, os, queue, signal, sys, threading, time
import urllib.error, urllib.request

import libipld

RELAY = os.environ.get("BLUESKY_CAR_RELAY", "https://relay1.us-east.bsky.network/xrpc")
UA = os.environ.get("BLUESKY_CAR_UA",
                    "ClickHouse datasets project (+https://github.com/ClickHouse/datasets)")
PAGE = 1000
EXHAUSTED = 3


def get(url, timeout=120, binary=False):
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        body = r.read()
    return body if binary else json.loads(body)


def get_retrying(url, attempts=5, binary=False, timeout=120):
    """429 and 5xx get exponential backoff; any other 4xx is final and not worth retrying."""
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


def norm_ts(v):
    """`createdAt` as ClickHouse will accept it, or None.

    Clients write whatever they like here and a single value ClickHouse cannot parse aborts the whole
    INSERT, taking the run down with it - so the parsing happens here, where one bad record costs one
    NULL. Nothing is lost: the original string stays in `record.createdAt`.
    """
    if not isinstance(v, str) or not v:
        return None
    try:
        dt = datetime.datetime.fromisoformat(v.strip().replace("Z", "+00:00"))
    except ValueError:
        return None
    if dt.tzinfo is not None:
        dt = dt.astimezone(datetime.timezone.utc).replace(tzinfo=None)
    if not 1970 <= dt.year <= 2200:
        return None
    return f"{dt:%Y-%m-%d %H:%M:%S}.{dt.microsecond // 1000:03d}"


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
    """(head, rev, generator of records) from a CAR file's bytes.

    A generator, not a list: a heavy repository holds ~170,000 records, and building them all plus one
    JSON string for the lot costs on the order of a gigabyte - times however many downloads are in
    flight. Streaming keeps a worker's footprint to one batch.
    """
    header, blocks = libipld.decode_car(car)
    roots = header.get("roots") or []
    if not roots:
        raise ValueError("CAR has no root")
    commit = blocks.get(roots[0])
    if not commit or "data" not in commit:
        raise ValueError("root is not a commit")

    def records():
        for key, vcid in walk(blocks, commit["data"]):
            body = blocks.get(vcid)
            if body is None:
                continue                               # record block absent from a partial CAR
            k = key.decode("utf-8", "replace")
            collection, _, rkey = k.partition("/")
            rec = jsonable(body)
            # A record is supposed to be a map, and the JSON column can only hold one, but nothing
            # stops a repository from committing a string or a list under a record key - one such
            # repository in the network aborts the whole INSERT with "JSON object should start with
            # '{'" and takes the chunk with it. Keep the value rather than dropping the record.
            if not isinstance(rec, dict):
                rec = {"$nonObject": rec}
            yield {
                "did": did,
                "collection": collection,
                "rkey": rkey,
                "cid": libipld.encode_cid(vcid),
                "created_at": norm_ts(rec.get("createdAt") if isinstance(rec, dict) else None),
                "record": rec,
            }

    return libipld.encode_cid(roots[0]), commit.get("rev") or "", records()


class Enumerator:
    """Round-robin over hosts, a listRepos page at a time, with its place kept on disk."""

    def __init__(self, state_dir):
        self.dir = state_dir
        os.makedirs(state_dir, exist_ok=True)
        self.cursors_path = os.path.join(state_dir, "cursors.json")
        self.pending_path = os.path.join(state_dir, "pending.jsonl")
        self.inflight_path = os.path.join(state_dir, "inflight.jsonl")
        s = {}
        if os.path.exists(self.cursors_path):
            s = json.load(open(self.cursors_path))
        self.cursors = s.get("cursors", {})
        self.exhausted = set(s.get("exhausted", []))
        self.hosts = s.get("hosts") or []
        self.pending = collections.deque()
        if os.path.exists(self.pending_path):
            for line in open(self.pending_path):
                if line.strip():
                    self.pending.append(tuple(json.loads(line)))
        # A chunk whose manifest was never committed is back on the queue. The loader deletes this
        # file only once the manifest has landed, so an interrupted chunk is retried rather than
        # silently skipped - which would leave its records in the table with nothing recording that
        # the repository was mirrored. Refetching is harmless: the records table is a
        # ReplacingMergeTree, so a repository fetched twice replaces its records.
        if os.path.exists(self.inflight_path):
            back = [tuple(json.loads(l)) for l in open(self.inflight_path) if l.strip()]
            for item in reversed(back):
                self.pending.appendleft(item)
            os.remove(self.inflight_path)
            if back:
                print(f"{len(back)} repositories from an interrupted chunk are back on the queue",
                      file=sys.stderr, flush=True)

    def save(self):
        tmp = self.cursors_path + ".tmp"
        json.dump({"cursors": self.cursors, "exhausted": sorted(self.exhausted),
                   "hosts": self.hosts}, open(tmp, "w"))
        os.replace(tmp, self.cursors_path)
        tmp = self.pending_path + ".tmp"
        with open(tmp, "w") as f:
            for item in self.pending:
                f.write(json.dumps(item) + "\n")
        os.replace(tmp, self.pending_path)

    def load_hosts(self):
        if self.hosts:
            return
        hosts, cursor = [], None
        while True:
            url = f"{RELAY}/com.atproto.sync.listHosts?limit=200" + (f"&cursor={cursor}" if cursor else "")
            d = get_retrying(url)
            page = d.get("hosts") or []
            hosts += [h["hostname"] for h in page
                      if h.get("status") == "active" and h.get("accountCount")]
            cursor = d.get("cursor")
            if not cursor or not page:
                break
        self.hosts = hosts
        print(f"{len(hosts)} active hosts", file=sys.stderr, flush=True)

    def fill(self, want):
        """Top the pending queue up to `want`, returning False when the network is exhausted."""
        self.load_hosts()
        progressed = True
        while len(self.pending) < want and progressed:
            progressed = False
            for host in self.hosts:
                if len(self.pending) >= want:
                    return True
                if host in self.exhausted:
                    continue
                cursor = self.cursors.get(host)
                url = (f"https://{host}/xrpc/com.atproto.sync.listRepos?limit={PAGE}"
                       + (f"&cursor={cursor}" if cursor else ""))
                try:
                    d = get_retrying(url, attempts=3)
                except Exception as e:
                    print(f"listRepos {host}: {e}", file=sys.stderr, flush=True)
                    self.exhausted.add(host)
                    continue
                repos = [r for r in (d.get("repos") or []) if r.get("active")]
                nxt = d.get("cursor")
                for r in repos:
                    self.pending.append((host, r["did"]))
                if not nxt or not (d.get("repos") or []):
                    self.exhausted.add(host)
                else:
                    self.cursors[host] = nxt
                    progressed = True
        return len(self.pending) > 0

    def take(self, n):
        out = []
        while self.pending and len(out) < n:
            out.append(self.pending.popleft())
        return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--repos", type=int, required=True, help="repositories to mirror this invocation")
    ap.add_argument("--jobs", type=int, default=32, help="concurrent repository downloads")
    ap.add_argument("--per-host", type=int, default=2, help="concurrent downloads per PDS")
    ap.add_argument("--manifest", required=True, help="JSONL, one line per repository attempted")
    ap.add_argument("--state", required=True, help="directory holding the enumeration's place")
    args = ap.parse_args()

    # A closed downstream pipe is how this ends when the loader is interrupted; it is not a crash.
    signal.signal(signal.SIGPIPE, signal.SIG_DFL)

    en = Enumerator(args.state)
    if not en.fill(args.repos):
        en.save()
        print("every host is exhausted", file=sys.stderr, flush=True)
        return EXHAUSTED
    batch_dids = en.take(args.repos)
    with open(en.inflight_path, "w") as f:
        for item in batch_dids:
            f.write(json.dumps(item) + "\n")
    en.save()
    print(f"{len(batch_dids)} repositories queued, {len(en.pending)} still pending",
          file=sys.stderr, flush=True)

    work = queue.Queue()
    for item in batch_dids:
        work.put(item)

    out_lock, man_lock = threading.Lock(), threading.Lock()
    host_slots = collections.defaultdict(lambda: threading.Semaphore(args.per_host))
    manifest = open(args.manifest, "a", encoding="utf-8")
    done = [0, 0]
    started = time.time()

    BATCH = 500

    def worker():
        while True:
            try:
                host, did = work.get_nowait()
            except queue.Empty:
                return
            car, err, head, rev, n = None, "", "", "", 0
            with host_slots[host]:
                try:
                    # A chunk ends only when its slowest repository does, so the retry budget here
                    # is a throughput decision, not just a reliability one: at 5 attempts x 600s one
                    # unresponsive host could hold a chunk for the best part of an hour while every
                    # other worker idled. Observed doing exactly that - a chunk that should take 50
                    # minutes took six hours. Worst case is now about three minutes.
                    car = get_retrying(
                        f"https://{host}/xrpc/com.atproto.sync.getRepo?did={did}",
                        binary=True, timeout=60, attempts=3)
                    head, rev, records = extract(did, car)
                    batch = []
                    for rec in records:
                        batch.append(json.dumps(rec, ensure_ascii=False, separators=(",", ":")))
                        if len(batch) >= BATCH:
                            n += len(batch)
                            blob = "\n".join(batch) + "\n"
                            batch.clear()
                            # One writer at a time: threads appending to one pipe interleave once the
                            # lines exceed PIPE_BUF, and records here run to tens of kilobytes.
                            with out_lock:
                                sys.stdout.write(blob)
                    if batch:
                        n += len(batch)
                        blob = "\n".join(batch) + "\n"
                        batch.clear()
                        with out_lock:
                            sys.stdout.write(blob)
                except Exception as e:
                    err = f"{type(e).__name__}: {e}"[:500]
            car_bytes = len(car) if car else 0
            car = None
            with man_lock:
                manifest.write(json.dumps({
                    "did": did, "pds": host, "rev": rev, "head": head,
                    "car_bytes": car_bytes, "record_count": n,
                    "fetched_at": int(time.time()), "error": err,
                }) + "\n")
                done[1 if err else 0] += 1
                m = done[0] + done[1]
                if m % 1000 == 0:
                    rate = m / max(time.time() - started, 1e-6)
                    print(f"{m}/{len(batch_dids)} repositories, {done[1]} failed, {rate:.0f}/s",
                          file=sys.stderr, flush=True)

    threads = [threading.Thread(target=worker, daemon=True) for _ in range(args.jobs)]
    for t in threads:
        t.start()
    for t in threads:
        t.join()
    try:
        sys.stdout.flush()
    except BrokenPipeError:
        return 1
    manifest.close()
    rate = (done[0] + done[1]) / max(time.time() - started, 1e-6)
    print(f"chunk done: {done[0]} mirrored, {done[1]} failed, {rate:.0f}/s",
          file=sys.stderr, flush=True)
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except BrokenPipeError:
        os._exit(1)
