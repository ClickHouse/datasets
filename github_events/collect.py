#!/usr/bin/env python3
"""Poll GitHub's public events firehose and stream it into ClickHouse.

    collect.py          reads its configuration from the environment; see firehose/run.sh

Why this exists. GH Archive has been losing most of the events since early 2026
(igrigorik/gharchive.org#310, #312, #320, #323) and its hourly files are the only public record,
so the only way to have a complete present is to collect it ourselves. This is a from-scratch
reimplementation of what the archive's crawler does, not a port of it.

What the API gives you, measured rather than assumed:

  - /events returns 100 events a page and THREE PAGES, and that is the server's limit rather
    than a choice made here. Page 4 is HTTP 422, "In order to keep the API fast for everyone,
    pagination is limited for this resource", and per_page does not raise it: asking for 300
    returns 100 and still reports rel="last" as page 3. 300 events is the entire buffer the API
    will ever show, there is no cursor, and there is no replay - an event that ages out before
    we poll is gone. The ceiling is read from the Link header rather than hardcoded, so if
    GitHub ever raises it this collector will use the extra pages without being changed.
  - x-poll-interval says 60. Honouring it would capture 300 of the several thousand events a
    minute that GitHub actually emits, so this does not honour it; it stays inside the published
    rate limit instead, which is the real constraint.
  - A CONDITIONAL REQUEST THAT RETURNS 304 STILL COSTS A REQUEST. This is widely believed to be
    free and it is not - measured unauthenticated, x-ratelimit-remaining went 58 -> 57 on a 304.
    ETags here save bandwidth and parsing, not quota.
  - 60 requests an hour unauthenticated, 5,000 a token. Sixty an hour is one a minute, which is
    the x-poll-interval case: USABLE COVERAGE NEEDS A TOKEN.

The shape of the loop. Fetch page 1. Every event we have not seen goes in the batch. If page 1
was entirely new, the window has moved further than one page and we fetch page 2, and the same
for page 3 - so in the steady state this is one request a cycle and it deepens by itself exactly
when it is falling behind. That is also the signal for the interval: a cycle that found no
overlap at all is a cycle that lost events, and the poll gets faster; a cycle that was mostly
overlap is wasting quota, and it gets slower.

It does not transform anything. The batch is the raw event JSON exactly as GitHub sent it, piped
into a wrapper script that hands it to the same SQL the hourly archive loader uses. There is one
definition of the eighty columns and the firehose cannot drift from the files.
"""
import collections
import json
import os
import re
import subprocess
import sys
import time
import urllib.error
import urllib.request

API = os.environ.get("GHE_API", "https://api.github.com/events")
# A safety bound only. The real ceiling comes from the Link header on page 1; this is here so a
# misreported header cannot send the collector into an unbounded page walk.
MAX_PAGES = int(os.environ.get("GHE_MAX_PAGES", "10"))
MIN_INTERVAL = float(os.environ.get("GHE_MIN_INTERVAL", "1"))
MAX_INTERVAL = float(os.environ.get("GHE_MAX_INTERVAL", "60"))
FLUSH_SECONDS = float(os.environ.get("GHE_FLUSH_SECONDS", "300"))
FLUSH_EVENTS = int(os.environ.get("GHE_FLUSH_EVENTS", "20000"))
SEEN_MAX = int(os.environ.get("GHE_SEEN_MAX", "200000"))
INSERT = os.environ["GHE_INSERT"]
STATS = os.environ.get("GHE_STATS", "")
SEED = os.environ.get("GHE_SEED", "")
TOKENS = [t for t in os.environ.get("GITHUB_TOKENS", "").replace(",", " ").split() if t]


def log(msg):
    sys.stderr.write("%s collect: %s\n" % (time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()), msg))
    sys.stderr.flush()


class Budget:
    """What one credential is allowed to spend, straight from the response headers.

    The limit is the only thing that bounds the poll rate, so it is tracked rather than assumed:
    every response carries x-ratelimit-remaining and x-ratelimit-reset, and the interval is held
    at whatever spreads what is left over the time left. Exhausting the hour would mean a gap of
    up to an hour, which is far worse than polling slightly slower.
    """

    def __init__(self, token):
        self.token = token
        self.remaining = 60 if token is None else 5000
        self.reset = time.time() + 3600

    def observe(self, headers):
        try:
            self.remaining = int(headers.get("x-ratelimit-remaining", self.remaining))
            self.reset = float(headers.get("x-ratelimit-reset", self.reset))
        except (TypeError, ValueError):
            pass

    def seconds_per_request(self):
        left = max(1.0, self.reset - time.time())
        return left / max(1, self.remaining)


def pool_seconds_per_request(budgets):
    """The pace the whole pool can sustain, not the pace one credential can.

    Each credential can spend `remaining` requests before its own reset, so it supports
    `remaining / time_left` requests a second, and the pool supports the sum of those. Pacing on a
    single budget instead - which is what this did - held ten tokens to the rate of one.

    It matters because a cycle costs up to three requests and the floor interval is a second, so a
    busy hour asks for around 10,800 requests. That is twice what one token has and comfortably
    inside what ten do: with a pool the collector runs at its floor instead of throttling itself
    against a limit it is nowhere near.
    """
    rate = sum(1.0 / b.seconds_per_request() for b in budgets)
    return 1.0 / rate if rate > 0 else 3600.0


def last_page(headers):
    """The last page number the server says exists, from the Link header.

    The page count is the server's to decide. Hardcoding 3 would be right today and wrong the
    day GitHub changes it in either direction - too few pages wastes the buffer, too many spends
    quota on 422s. Link gives the answer on every response.
    """
    link = headers.get("Link") or ""
    for part in link.split(","):
        if 'rel="last"' in part:
            # ANCHORED ON [?&] ON PURPOSE. Splitting on "page=" also matches "per_page=", and
            # the URL carries both - the naive version returned 300 for a header whose last
            # page is 3, which would have spent every cycle collecting 422s.
            m = re.search(r"[?&]page=(\d+)", part)
            return int(m.group(1)) if m else None
    return None


def fetch(page, etag, budget):
    """One conditional GET. Returns (status, events, headers)."""
    # per_page=100 ALWAYS. The default is 30, and GitHub then offers ten pages of thirty to
    # cover the same 300-event buffer - ten requests for what three can fetch. The first version
    # of this asked for the bare endpoint and spent three times the quota for identical data;
    # the Link header saying "10 pages" is what gave it away.
    url = "%s?per_page=100&page=%d" % (API, page)
    req = urllib.request.Request(url, headers={
        "Accept": "application/vnd.github+json",
        "X-GitHub-Api-Version": "2022-11-28",
        "User-Agent": "clickhouse-datasets-github-events",
    })
    if budget.token:
        req.add_header("Authorization", "Bearer " + budget.token)
    if etag:
        req.add_header("If-None-Match", etag)
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            budget.observe(r.headers)
            return r.status, json.loads(r.read().decode("utf-8")), r.headers
    except urllib.error.HTTPError as e:
        budget.observe(e.headers)
        if e.code == 304:
            return 304, [], e.headers
        # 401 IS THE ONE THAT HIDES. A token that has expired or been revoked still looks like a
        # token from here - GITHUB_TOKENS is set, so the health table would go on reporting
        # authenticated = 1 while the collector quietly captured nothing. Say it loudly.
        if e.code == 401:
            log("HTTP 401: the token is expired, revoked or malformed - CAPTURING NOTHING "
                "until GITHUB_TOKENS is fixed")
        # 403 and 429 are the rate limiter; anything else is GitHub having a moment. Both are
        # handled the same way - back off and let the budget maths slow the loop down.
        elif e.code != 422:
            log("page %d: HTTP %d %s" % (page, e.code, e.reason))
        return e.code, [], e.headers
    except Exception as e:                                  # network, DNS, timeout, bad JSON
        log("page %d: %s" % (page, e))
        return 0, [], {}


def seed_seen(seen):
    """Prime the duplicate filter from what is already in the table.

    Without this a restart re-inserts whatever is still in the API's 300-event window. The
    collector's own dedup is in memory and does not survive it.
    """
    if not SEED:
        return
    try:
        out = subprocess.run([SEED], capture_output=True, text=True, timeout=120)
        ids = [l.strip() for l in out.stdout.split("\n") if l.strip()]
        for i in ids:
            seen[i] = None
        log("seeded %d recent ids from the table" % len(ids))
    except Exception as e:
        log("could not seed from the table (%s); a restart may re-insert up to 300 events" % e)


def pipe(script, data, what):
    """Hand a batch to one of the generated wrapper scripts."""
    try:
        p = subprocess.run([script], input=data, capture_output=True, text=True)
        if p.returncode != 0:
            log("%s failed: %s" % (what, (p.stderr or "").strip()[:400]))
            return False
        return True
    except Exception as e:
        log("%s failed: %s" % (what, e))
        return False


def main():
    budgets = [Budget(t) for t in TOKENS] or [Budget(None)]
    log("%d credential(s); %s" % (len(budgets), "authenticated" if TOKENS else
                                  "UNAUTHENTICATED - 60 requests an hour, expect to capture a few percent"))
    seen = collections.OrderedDict()
    seed_seen(seen)
    etags = {}
    batch = []
    interval = MIN_INTERVAL if TOKENS else 60.0
    last_flush = time.time()
    stat = collections.Counter()
    stat_minute = int(time.time() // 60)
    pages = 3                                                # until the first Link header says

    while True:
        # Spend from whichever credential has the most room.
        budget = max(budgets, key=lambda b: b.remaining)
        new_here = overlap_here = 0
        deepest = 0

        for page in range(1, min(pages, MAX_PAGES) + 1):
            status, events, headers = fetch(page, etags.get(page), budget)
            deepest = page
            stat["requests"] += 1
            if status == 401:
                stat["unauthorized"] += 1
            stat["http_%d" % (status if status in (200, 304) else 0 if status == 0 else 4)] += 1
            if status == 304:
                break                                        # page 1 unchanged: nothing to do
            if status == 422:
                # "pagination is limited for this resource" - we asked past the real ceiling.
                # Believe the server over the Link header and stop asking.
                log("page %d is past the server's pagination limit; capping at %d" % (page, page - 1))
                pages = max(1, page - 1)
                break
            if status != 200:
                time.sleep(min(MAX_INTERVAL, interval * 4))  # rate limited or broken; back off
                break
            etags[page] = headers.get("ETag")
            if page == 1:
                seen_last = last_page(headers)
                if seen_last and seen_last != pages:
                    log("the API now offers %d pages (was %d)" % (seen_last, pages))
                    pages = seen_last
            page_new = 0
            for e in events:
                i = e.get("id")
                if i is None or i in seen:
                    overlap_here += 1
                    continue
                seen[i] = None
                batch.append(json.dumps(e, separators=(",", ":")))
                page_new += 1
            new_here += page_new
            stat["events_seen"] += len(events)
            # Caught up inside this page - no reason to pay for the next one.
            if page_new < len(events):
                break

        stat["cycles"] += 1
        stat["events_new"] += new_here
        stat["overlap"] += overlap_here
        if new_here and not overlap_here:
            stat["lost_ground"] += 1
        stat["deepest"] = max(stat["deepest"], deepest)

        while len(seen) > SEEN_MAX:
            seen.popitem(last=False)

        # The interval follows the overlap. No overlap at all means the window moved past us and
        # events were lost; plenty of overlap means we are paying for data we already have.
        if new_here and not overlap_here:
            interval = max(MIN_INTERVAL, interval / 2)
        elif overlap_here > new_here * 2:
            interval = min(MAX_INTERVAL, interval * 1.2)
        # ...but never faster than the remaining quota can sustain. Across every credential, not
        # just the one this cycle happened to pick.
        interval = max(interval, pool_seconds_per_request(budgets))

        now = time.time()
        if batch and (len(batch) >= FLUSH_EVENTS or now - last_flush >= FLUSH_SECONDS):
            if pipe(INSERT, "\n".join(batch) + "\n", "insert"):
                stat["inserted"] += len(batch)
                batch = []
                last_flush = now
            elif len(batch) > FLUSH_EVENTS * 4:
                log("dropping %d buffered events after repeated insert failures" % len(batch))
                batch = []
                last_flush = now

        minute = int(now // 60)
        if minute != stat_minute:
            line = "\t".join(str(x) for x in (
                time.strftime("%Y-%m-%d %H:%M:00", time.gmtime(stat_minute * 60)),
                stat["cycles"], stat["requests"], stat["http_200"], stat["http_304"],
                stat["http_4"] + stat["http_0"], stat["events_seen"], stat["events_new"],
                stat["overlap"], stat["lost_ground"], stat["deepest"],
                budget.remaining, int(interval * 1000),
                # A token that is rejected is not authentication, whatever the config says.
                1 if TOKENS and not stat["unauthorized"] else 0))
            if STATS:
                pipe(STATS, line + "\n", "stats")
            log("%d new, %d overlap, %d requests, %d cycles that lost ground, interval %.1fs, quota %d"
                % (stat["events_new"], stat["overlap"], stat["requests"],
                   stat["lost_ground"], interval, budget.remaining))
            stat = collections.Counter()
            stat_minute = minute

        time.sleep(interval)


if __name__ == "__main__":
    main()
