#!/usr/bin/env python3
"""Docker Hub metadata collector: the live push feed, tags, layers, and a namespace backfill.

    collect.py <state dir> <spool dir>

Runs until killed. Everything it learns goes to JSONEachRow spool files, <spool>/<table>.<n>.ready,
which the caller (update/run.sh) inserts and deletes; every table is a ReplacingMergeTree keyed so
that inserting a file twice changes nothing. What it has already seen lives in <state>/state.sqlite,
so a restart neither refetches nor rewrites.

One budget for everything: Docker Hub allows an anonymous IP 180 requests a minute across search
and the v2 API together, and its terms allow automated access "through documented APIs and within
published limits". The collector paces itself to DOCKER_HUB_RPM (default 150), stops when the
x-ratelimit-remaining header runs low, and sleeps to the reset on a 429. It uses one IP and no
credentials; it does not try to get around the limit.

The work, highest priority first:
  feed       the catalog search sorted by update time, about once a minute (200 newest visible)
  tags       the 100 most recently pushed tags of a repository the feed just showed, coalesced to
             one read per repository per DOCKER_HUB_REPO_GAP seconds
  layers     the platform images and layers of a tag whose image digests are new
  namespace  a namespace's 100 most pulled repositories (and 100 most recently pushed, if it has
             more) - exact pull counts and sizes; anonymous listing reaches no further
  btags      up to 1,000 tags of a repository found by the namespace backfill (lowest)
DOCKER_HUB_BACKFILL_SHARE of the requests (default 0.15) go to the backfill even while live work
is waiting, so it always moves.
"""
import json, os, random, signal, sqlite3, sys, time, urllib.error, urllib.parse, urllib.request
from datetime import datetime, timezone

STATE, SPOOL = sys.argv[1], sys.argv[2]
RPM = float(os.environ.get("DOCKER_HUB_RPM", "150"))
REPO_GAP = float(os.environ.get("DOCKER_HUB_REPO_GAP", "600"))
BACKFILL_SHARE = float(os.environ.get("DOCKER_HUB_BACKFILL_SHARE", "0.15"))
SPOOL_SECONDS = float(os.environ.get("DOCKER_HUB_SPOOL_SECONDS", "300"))
NAMESPACE_REFRESH = float(os.environ.get("DOCKER_HUB_NAMESPACE_REFRESH", str(30 * 86400)))
MAX_PAGES = int(os.environ.get("DOCKER_HUB_MAX_PAGES", "10"))  # anonymous tag listing ends at 1,000 (403 beyond)
UA = os.environ.get("DOCKER_HUB_UA", "ClickHouse public datasets (datasets@clickhouse.com)")
HUB = "https://hub.docker.com"
PRIORITY = {"tags": 1, "layers": 2, "namespace": 3, "btags": 4}
BACKFILL = ("namespace", "btags")

os.makedirs(STATE, exist_ok=True)
os.makedirs(SPOOL, exist_ok=True)
db = sqlite3.connect(os.path.join(STATE, "state.sqlite"), isolation_level=None)
db.executescript("""
PRAGMA journal_mode = WAL;
PRAGMA synchronous = NORMAL;
CREATE TABLE IF NOT EXISTS queue (kind TEXT, key TEXT, arg TEXT, not_before REAL, attempts INT DEFAULT 0,
                                  PRIMARY KEY (kind, key));
CREATE INDEX IF NOT EXISTS queue_due ON queue (kind, not_before);
CREATE TABLE IF NOT EXISTS tags_seen (repo TEXT, tag TEXT, digest TEXT, pushed TEXT, PRIMARY KEY (repo, tag)) WITHOUT ROWID;
CREATE TABLE IF NOT EXISTS digests_seen (digest TEXT PRIMARY KEY) WITHOUT ROWID;
CREATE TABLE IF NOT EXISTS repo_fetched (repo TEXT PRIMARY KEY, at REAL) WITHOUT ROWID;
CREATE TABLE IF NOT EXISTS namespaces (ns TEXT PRIMARY KEY, next_at REAL) WITHOUT ROWID;
CREATE INDEX IF NOT EXISTS namespaces_due ON namespaces (next_at);
CREATE TABLE IF NOT EXISTS kv (k TEXT PRIMARY KEY, v TEXT);
""")


def kv_get(k, default=None):
    r = db.execute("SELECT v FROM kv WHERE k = ?", (k,)).fetchone()
    return r[0] if r else default


def kv_set(k, v):
    db.execute("INSERT OR REPLACE INTO kv VALUES (?, ?)", (k, str(v)))


def log(msg):
    print(f"{datetime.now(timezone.utc):%Y-%m-%dT%H:%M:%SZ} [docker_hub collect] {msg}", file=sys.stderr, flush=True)


# ---------------------------------------------------------------------------------------------
# Spool: one open file per table, renamed to .ready every SPOOL_SECONDS. A row is written to the
# open file before the state change that records it is committed, so after a crash the open files
# hold everything committed and maybe a little more, which is redone; the next run publishes them
# and the ReplacingMergeTree keys absorb the repeats.
# ---------------------------------------------------------------------------------------------
class Spool:
    def __init__(self):
        self.files, self.opened = {}, time.time()
        self.stats = self.new_stats()
        # files left open by a previous run hold rows whose state is committed: publish them
        for name in os.listdir(SPOOL):
            if name.endswith(".open"):
                os.rename(os.path.join(SPOOL, name), os.path.join(SPOOL, name[:-5] + ".ready"))

    @staticmethod
    def new_stats():
        return {"requests": {}, "http_429": 0, "errors": 0, "updates": 0, "tags": 0, "layers": 0,
                "repositories": 0, "feed_gap_seconds": 0.0}

    def write(self, table, row):
        f = self.files.get(table)
        if f is None:
            n = f"{table}.{int(time.time() * 1000)}.{os.getpid()}"
            f = self.files[table] = open(os.path.join(SPOOL, n + ".open"), "w")
        f.write(json.dumps(row, ensure_ascii=False, separators=(",", ":")) + "\n")
        if table in self.stats:
            self.stats[table] += 1

    def rotate(self, force=False):
        now = time.time()
        if not force and now - self.opened < SPOOL_SECONDS:
            return
        s = self.stats
        queued = {k: n for k, n in db.execute("SELECT kind, count(*) FROM queue GROUP BY kind")}
        self.write("collector", {
            "period_end": int(now), "seconds": int(now - self.opened), "requests": s["requests"],
            "http_429": s["http_429"], "errors": s["errors"], "updates": s["updates"], "tags": s["tags"],
            "layers": s["layers"], "repositories": s["repositories"],
            "feed_gap_seconds": round(s["feed_gap_seconds"], 3), "queued": queued, "pid": os.getpid()})
        for table, f in self.files.items():
            f.close()
            os.rename(f.name, f.name[:-5] + ".ready")
        self.files, self.opened, self.stats = {}, now, self.new_stats()


spool = Spool()


# ---------------------------------------------------------------------------------------------
# HTTP, paced
# ---------------------------------------------------------------------------------------------
class Gone(Exception):
    pass


last_request = 0.0


def get(url, kind):
    """GET a Docker Hub JSON document, inside the budget. Raises Gone on 404, returns None on a
    failure worth retrying later."""
    global last_request
    while True:
        wait = 60.0 / RPM - (time.time() - last_request)
        if wait > 0:
            time.sleep(wait)
        last_request = time.time()
        spool.stats["requests"][kind] = spool.stats["requests"].get(kind, 0) + 1
        req = urllib.request.Request(url, headers={"User-Agent": UA, "Accept": "application/json"})
        try:
            with urllib.request.urlopen(req, timeout=60) as r:
                body = json.load(r)
                remaining, reset = r.headers.get("x-ratelimit-remaining"), r.headers.get("x-ratelimit-reset")
                if remaining is not None and reset and int(remaining) < 5:
                    pause = max(1.0, float(reset) - time.time() + 1)
                    log(f"rate limit nearly spent ({remaining} left); pausing {pause:.0f} s")
                    time.sleep(min(pause, 120))
                return body
        except urllib.error.HTTPError as e:
            if e.code == 429:
                spool.stats["http_429"] += 1
                reset = e.headers.get("x-ratelimit-reset")
                pause = max(5.0, float(reset) - time.time() + 1) if reset else 60.0
                log(f"429 on {kind}; pausing {pause:.0f} s")
                time.sleep(min(pause, 300))
                continue
            if e.code in (403, 404, 410):  # 403: past the end of what anonymous paging shows
                raise Gone(url)
            spool.stats["errors"] += 1
            log(f"HTTP {e.code} on {url}")
            return None
        except Exception as e:  # network, timeout, bad JSON
            spool.stats["errors"] += 1
            log(f"{type(e).__name__} on {url}: {e}")
            time.sleep(5)
            return None


def ts(s):
    """Docker Hub ISO timestamp -> ClickHouse-readable text, or None."""
    if not s or s.startswith("0001-"):
        return None
    return s.replace("T", " ").rstrip("Z")


def repo_name(name):
    return name if "/" in name else "library/" + name


def q(s):
    return urllib.parse.quote(s, safe="")


# ---------------------------------------------------------------------------------------------
# Queue
# ---------------------------------------------------------------------------------------------
def enqueue(kind, key, arg="", not_before=0.0, replace=False):
    verb = "INSERT OR REPLACE" if replace else "INSERT OR IGNORE"
    db.execute(f"{verb} INTO queue (kind, key, arg, not_before) VALUES (?, ?, ?, ?)", (kind, key, arg, not_before))


def next_job(prefer_backfill):
    now = time.time()
    kinds = sorted(PRIORITY, key=PRIORITY.get)
    if prefer_backfill:  # the two backfills take turns at random, or the namespaces would starve btags
        kinds = random.sample(BACKFILL, 2) + [k for k in kinds if k not in BACKFILL]
    for kind in kinds:
        r = db.execute("SELECT kind, key, arg, attempts FROM queue WHERE kind = ? AND not_before <= ? "
                       "ORDER BY not_before LIMIT 1", (kind, now)).fetchone()
        if r:
            return r
    return None


def done(kind, key):
    db.execute("DELETE FROM queue WHERE kind = ? AND key = ?", (kind, key))


def retry(kind, key, attempts):
    if attempts >= 5:
        log(f"giving up on {kind} {key} after {attempts} attempts")
        done(kind, key)
    else:
        db.execute("UPDATE queue SET attempts = attempts + 1, not_before = ? WHERE kind = ? AND key = ?",
                   (time.time() + 60 * 2 ** attempts, kind, key))


# ---------------------------------------------------------------------------------------------
# Work
# ---------------------------------------------------------------------------------------------
def poll_feed():
    """Read the newest updates; page two only when page one does not reach back to the last poll."""
    newest_before = kv_get("feed_newest")
    seen_newest = newest_before
    reached = False
    for start in (0, 100):
        body = get(f"{HUB}/api/search/v3/catalog/search?query=&from={start}&size=100"
                   f"&sort=updated_at&order=desc", "feed")
        if body is None:
            return False
        results = body.get("results") or []
        now = int(time.time())
        db.execute("BEGIN")
        for r in results:
            up = r.get("updated_at")
            if not up:
                continue
            if newest_before and up <= newest_before:
                reached = True
                continue
            repo = repo_name(r.get("id") or r.get("name") or "")
            plan = ((r.get("rate_plans") or [{}])[0]) or {}
            rp = ((plan.get("repositories") or [{}])[0]) or {}
            spool.write("updates", {
                "repo": repo, "updated_at": ts(up), "observed_at": now, "created_at": ts(r.get("created_at")),
                "publisher": (r.get("publisher") or {}).get("name") or repo.split("/")[0],
                "type": r.get("type") or "", "source": r.get("source") or "",
                "short_description": r.get("short_description") or "",
                "star_count": r.get("star_count") or 0, "pull_count_bucket": str(rp.get("pull_count") or ""),
                "is_official": bool(rp.get("is_official")), "is_automated": bool(rp.get("is_automated")),
                "archived": bool(rp.get("archived")), "last_pulled_at": ts(rp.get("last_pulled_at")),
                "operating_systems": [o.get("name", "") for o in plan.get("operating_systems") or []],
                "architectures": [a.get("name", "") for a in plan.get("architectures") or []]})
            if seen_newest is None or up > seen_newest:
                seen_newest = up
            # coalesce: a repository read less than REPO_GAP ago waits until the gap has passed
            last = db.execute("SELECT at FROM repo_fetched WHERE repo = ?", (repo,)).fetchone()
            enqueue("tags", repo, "live", (last[0] + REPO_GAP) if last else 0.0)
            ns = repo.split("/")[0]
            # a namespace new to us is listed now; a known one waits for its monthly refresh
            if db.execute("INSERT OR IGNORE INTO namespaces VALUES (?, ?)",
                          (ns, time.time() + NAMESPACE_REFRESH)).rowcount:
                enqueue("namespace", ns, "pull_count")
        if seen_newest:
            kv_set("feed_newest", seen_newest)
        db.execute("COMMIT")
        if reached or not newest_before or not results:
            break
    if newest_before and not reached and results:
        # Both pages are newer than the last poll: the pushes between are out of sight.
        oldest = min(r["updated_at"] for r in results if r.get("updated_at"))
        gap = (datetime.fromisoformat(oldest.replace("Z", "+00:00"))
               - datetime.fromisoformat(newest_before.replace("Z", "+00:00"))).total_seconds()
        if gap > 0:
            spool.stats["feed_gap_seconds"] += gap
            log(f"feed gap: {gap:.0f} s of pushes went past between two polls")
    return True


def record_tags(repo, tags, via, layers_since=None):
    """Write the tags whose (digest, push) is new; queue layer reads for the new image digests of
    tags pushed since layers_since (ISO text). Returns how many were new."""
    new = 0
    now = int(time.time())
    for t in tags:
        name = t.get("name")
        if name is None:
            continue
        digest, pushed = t.get("digest") or "", t.get("tag_last_pushed") or ""
        old = db.execute("SELECT digest, pushed FROM tags_seen WHERE repo = ? AND tag = ?", (repo, name)).fetchone()
        if old and old[0] == digest and old[1] == pushed:
            continue
        new += 1
        images = t.get("images") or []
        spool.write("tags", {
            "repo": repo, "tag": name, "tag_last_pushed": ts(pushed) or "1970-01-01 00:00:00", "digest": digest,
            "media_type": t.get("media_type") or "", "content_type": t.get("content_type") or "",
            "first_seen_at": now, "via": via, "tag_id": t.get("id") or 0, "last_updated": ts(t.get("last_updated")),
            "last_updater_username": t.get("last_updater_username") or "", "full_size": t.get("full_size") or 0,
            "tag_status": t.get("tag_status") or "", "tag_last_pulled": ts(t.get("tag_last_pulled")),
            # an array of objects: the tables are ATTACHed, so their Nested columns are not flattened
            "images": [{"digest": i.get("digest") or "", "architecture": i.get("architecture") or "",
                        "variant": i.get("variant") or "", "os": i.get("os") or "",
                        "os_version": i.get("os_version") or "", "size": i.get("size") or 0,
                        "status": i.get("status") or "", "last_pushed": ts(i.get("last_pushed")),
                        "last_pulled": ts(i.get("last_pulled"))} for i in images]})
        db.execute("INSERT OR REPLACE INTO tags_seen VALUES (?, ?, ?, ?)", (repo, name, digest, pushed))
        if layers_since is not None and pushed >= layers_since:
            for i in images:
                d = i.get("digest")
                if d and not db.execute("SELECT 1 FROM digests_seen WHERE digest = ?", (d,)).fetchone():
                    enqueue("layers", f"{repo}:{name}", "")
                    break
    return new


def iso(t):
    return datetime.fromtimestamp(t, timezone.utc).strftime("%Y-%m-%dT%H:%M:%S")


def do_tags(repo, arg):
    """Live: the newest tags. For a repository read before, page on while every tag on the page is
    new; for one never read, take one page and leave the rest to the backfill - with no history
    every tag looks new. Layers are queued for the tags pushed since the previous read (or in the
    last hour, the first time)."""
    ns, name = repo.split("/", 1)
    prev = db.execute("SELECT at FROM repo_fetched WHERE repo = ?", (repo,)).fetchone()
    since = iso((prev[0] if prev else time.time() - 3600) - 60)
    page = 1
    while True:
        body = get(f"{HUB}/v2/namespaces/{q(ns)}/repositories/{q(name)}/tags?page_size=100&page={page}"
                   f"&ordering=last_updated", "tags")
        if body is None:
            return False
        tags = body.get("results") or []
        db.execute("BEGIN")
        new = record_tags(repo, tags, "live", since)
        db.execute("INSERT OR REPLACE INTO repo_fetched VALUES (?, ?)", (repo, time.time()))
        more = body.get("next") and page < MAX_PAGES
        if more and not prev:
            enqueue("btags", repo, str(page + 1))
        db.execute("COMMIT")
        if not prev or new < len(tags) or not more:
            return True
        page += 1


def do_layers(key):
    repo, tag = key.rsplit(":", 1) if key.count(":") else (key, "latest")
    ns, name = repo.split("/", 1)
    body = get(f"{HUB}/v2/repositories/{q(ns)}/{q(name)}/tags/{q(tag)}/images", "layers")
    if body is None:
        return False
    now = int(time.time())
    db.execute("BEGIN")
    for i in body if isinstance(body, list) else []:
        d = i.get("digest")
        if not d or db.execute("SELECT 1 FROM digests_seen WHERE digest = ?", (d,)).fetchone():
            continue
        layers = i.get("layers") or []
        spool.write("layers", {
            "digest": d, "repo": repo, "tag": tag, "observed_at": now,
            "architecture": i.get("architecture") or "", "variant": i.get("variant") or "", "os": i.get("os") or "",
            "size": i.get("size") or 0, "last_pushed": ts(i.get("last_pushed")),
            "layers": [{"digest": l.get("digest") or "", "size": l.get("size") or 0,
                        "instruction": l.get("instruction") or ""} for l in layers]})
        db.execute("INSERT OR IGNORE INTO digests_seen VALUES (?)", (d,))
    db.execute("COMMIT")
    return True


def do_namespace(ns, arg):
    """A namespace's repositories. Anonymous listing stops at the 100th repository (403 "pagination
    offset too large for anonymous requests"), so a namespace is read as its 100 most pulled and,
    when it has more than 100, its 100 most recently pushed as well: arg is "pull_count", then
    "last_updated:<smallest pull count of the first read>" - a repository pulled more than that was
    already written by the first read. Each repository found is queued for a tags backfill."""
    order, _, floor = (arg or "pull_count").partition(":")
    body = get(f"{HUB}/v2/namespaces/{q(ns)}/repositories?page_size=100&ordering={order}", "namespace")
    if body is None:
        return False
    now = int(time.time())
    total = body.get("count") or 0
    results = body.get("results") or []
    db.execute("BEGIN")
    for r in results:
        if floor and (r.get("pull_count") or 0) > int(floor):
            continue
        repo = f"{r.get('namespace') or ns}/{r.get('name')}"
        spool.write("repositories", {
            "repo": repo, "fetched_at": now, "namespace": r.get("namespace") or ns,
            "repository_type": r.get("repository_type") or "", "status": r.get("status") or 0,
            "status_description": r.get("status_description") or "", "description": r.get("description") or "",
            "is_private": bool(r.get("is_private")), "star_count": r.get("star_count") or 0,
            "pull_count": r.get("pull_count") or 0, "last_updated": ts(r.get("last_updated")),
            "last_modified": ts(r.get("last_modified")), "date_registered": ts(r.get("date_registered")),
            "affiliation": r.get("affiliation") or "", "media_types": r.get("media_types") or [],
            "content_types": r.get("content_types") or [],
            "categories": [c.get("slug", "") if isinstance(c, dict) else str(c) for c in r.get("categories") or []],
            "storage_size": r.get("storage_size") or 0, "source": r.get("source"),
            "listing_truncated": total > 100})
        if not db.execute("SELECT 1 FROM repo_fetched WHERE repo = ?", (repo,)).fetchone():
            enqueue("btags", repo, "1")
    done("namespace", ns)
    if order == "pull_count" and total > 100 and results:
        enqueue("namespace", ns, "last_updated:" + str(min(r.get("pull_count") or 0 for r in results)))
    else:
        db.execute("INSERT OR REPLACE INTO namespaces VALUES (?, ?)", (ns, time.time() + NAMESPACE_REFRESH))
    db.execute("COMMIT")
    return True


def do_btags(repo, arg):
    """Backfill: one page of every tag of a repository, oldest page last."""
    page = int(arg or "1")
    ns, name = repo.split("/", 1)
    body = get(f"{HUB}/v2/namespaces/{q(ns)}/repositories/{q(name)}/tags?page_size=100&page={page}"
               f"&ordering=last_updated", "btags")
    if body is None:
        return False
    db.execute("BEGIN")
    record_tags(repo, body.get("results") or [], "backfill")
    done("btags", repo)
    if body.get("next") and page < MAX_PAGES:
        enqueue("btags", repo, str(page + 1), replace=True)
    else:
        db.execute("INSERT OR REPLACE INTO repo_fetched VALUES (?, ?)", (repo, time.time()))
    db.execute("COMMIT")
    return True


def refresh_namespaces():
    """Keep about 1,000 due namespaces queued, the longest-due first: a seed's next_at is its rank
    (seconds after the epoch), so seeds go in file order, ahead of every monthly refresh."""
    now = time.time()
    queued = db.execute("SELECT count(*) FROM queue WHERE kind = 'namespace'").fetchone()[0]
    for ns, due in db.execute("SELECT ns, next_at FROM namespaces WHERE next_at <= ? ORDER BY next_at LIMIT ?",
                              (now, max(0, 1000 - queued))).fetchall():
        enqueue("namespace", ns, "pull_count", due)
        db.execute("UPDATE namespaces SET next_at = ? WHERE ns = ?", (now + NAMESPACE_REFRESH, ns))


def import_seeds():
    """Namespaces to backfill, one per line, most important first, from <state>/seeds/*.txt; each
    file is read once. next_at is the line number, so refresh_namespaces takes them in order."""
    d = os.path.join(STATE, "seeds")
    if not os.path.isdir(d):
        return
    for name in sorted(os.listdir(d)):
        if not name.endswith(".txt"):
            continue
        path = os.path.join(d, name)
        n = 0
        db.execute("BEGIN")
        with open(path) as f:
            for line in f:
                ns = line.strip().lower()
                if ns and "/" not in ns:
                    n += 1
                    db.execute("INSERT OR IGNORE INTO namespaces VALUES (?, ?)", (ns, n))
        db.execute("COMMIT")
        os.rename(path, path + ".imported")
        log(f"imported {n} seed namespaces from {name}")


# ---------------------------------------------------------------------------------------------
def main():
    stop = []
    signal.signal(signal.SIGTERM, lambda *a: stop.append(1))
    import_seeds()
    feed_interval, next_feed, n = 60.0, 0.0, 0
    next_refresh = 0.0
    log(f"started: {RPM:g} requests/minute, backfill share {BACKFILL_SHARE:g}")
    parent = os.getppid()
    while not stop and os.getppid() == parent:  # an orphan's spool would never be inserted
        now = time.time()
        if now >= next_refresh:
            refresh_namespaces()
            next_refresh = now + 600
        if now >= next_feed:
            poll_feed()
            next_feed = time.time() + feed_interval
        else:
            n += 1
            prefer_backfill = random.random() < BACKFILL_SHARE
            job = next_job(prefer_backfill)
            if job is None:
                time.sleep(min(5.0, max(0.0, next_feed - time.time())))
            else:
                kind, key, arg, attempts = job
                try:
                    ok = {"tags": lambda: do_tags(key, arg), "layers": lambda: do_layers(key),
                          "namespace": lambda: do_namespace(key, arg), "btags": lambda: do_btags(key, arg)}[kind]()
                    if ok and kind in ("tags", "layers"):
                        done(kind, key)
                    elif not ok:
                        retry(kind, key, attempts)
                except Gone:
                    if db.in_transaction:
                        db.execute("ROLLBACK")
                    done(kind, key)
                    if kind == "btags":  # deleted, or past the 1,000th tag: either way finished
                        db.execute("INSERT OR REPLACE INTO repo_fetched VALUES (?, ?)", (key, time.time()))
        spool.rotate()
    spool.rotate(force=True)
    log("stopped")


if __name__ == "__main__":
    main()
