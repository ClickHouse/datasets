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
  - THE TIMELINE RUNS ABOUT FIVE MINUTES BEHIND. An event polled now carries a created_at of
    roughly five minutes ago (measured 2026-11-22: 5.1 minutes). Nothing here can close that,
    and it is worth knowing before reading a freshness check: the newest row in the table lags
    real time by the API's delay plus however long the current batch has been buffered.
  - A CONDITIONAL REQUEST THAT RETURNS 304 STILL COSTS A REQUEST. This is widely believed to be
    free and it is not - measured unauthenticated, x-ratelimit-remaining went 58 -> 57 on a 304.
    ETags here save bandwidth and parsing, not quota.
  - 60 requests an hour unauthenticated, 5,000 a token. Sixty an hour is one a minute, which is
    the x-poll-interval case: USABLE COVERAGE NEEDS A TOKEN. And a token is not automatically
    worth 5,000 - nine of the ten in GITHUB_TOKENS report a limit of 60 and always have, which
    is the whole reason the pacing below works on the pool rather than on a token. See the note
    in Budget.observe.
  - A GitHub App installation token has a REST pool of its own: 15,000 an hour for the
    ClickHouse organisation's installation of the clickhouse_github App, three times the rest of
    the pool together. It is used alongside GITHUB_TOKENS when CLICKHOUSE_GITHUB_APP_ID and
    CLICKHOUSE_GITHUB_APP_KEY are set; see AppToken. Measured on 2026-12-18 with that pool, a
    sweep every 0.5 s lost ground once in 1,080 sweeps, against 40-50% at 1.95 s, and held
    99.99% of what OpenDigger's archive had for the same minutes. That is the whole stream.

The shape of the loop. A sweep asks for every page the endpoint offers, all at once; every
event not seen before goes in the batch. Sweeps are issued on the quota's pace and read in the
order they were issued, so the next one goes out without waiting for the last to come back -
what matters is the time between sweeps, and a sweep that took a second longer than usual must
not push the next one a second later. Simultaneity within a sweep is not an optimisation
either: fetched one after another the three pages come back covering much the same ground,
because the feed moves under the pagination while the requests walk it, and three serial
requests measured 204 distinct events where three concurrent ones measured 297.

The health signal is the overlap between consecutive sweeps. Two sweeps that share nothing have
a hole between them, and the endpoint offers no way back: it holds the last 300 events and that
is all. Overlap is also the dial - a sweep that is nearly all overlap is wasting quota and the
interval grows; one that is nearly all new is close to the edge and it shrinks. Page 1 cannot
provide that signal on its own, because it does not drift forwards: it holds the same hundred
events for about a second and then replaces every one of them, so two page 1s either match
exactly or share nothing.

It does not transform anything. The batch is the raw event JSON exactly as GitHub sent it, piped
into a wrapper script that hands it to the same SQL the hourly archive loader uses. There is one
definition of the eighty columns and the firehose cannot drift from the files.
"""
import calendar
import collections
import concurrent.futures
import json
import os
import re
import signal
import subprocess
import sys
import threading
import time
import urllib.error
import urllib.request

API = os.environ.get("GHE_API", "https://api.github.com/events")
# A safety bound only. The real ceiling comes from the Link header on page 1; this is here so a
# misreported header cannot send the collector into an unbounded page walk.
MAX_PAGES = int(os.environ.get("GHE_MAX_PAGES", "10"))
# A floor on the adaptive interval only; in practice the quota sets the pace, not this.
MIN_INTERVAL = float(os.environ.get("GHE_MIN_INTERVAL", "0.3"))
# How many sweeps may be on the wire at once. More than one is what makes the period the pace
# rather than the pace plus however long the last sweep happened to take - see the note in the
# loop. It has to cover the sweep's latency divided by the pace: a sweep takes 1.4-1.8 s and
# sometimes longer, and with the App in the pool the pace is about 0.5 s, so two would hold the
# period at ~0.85 s whatever the quota allowed. Eight leaves room for the slow ones.
MAX_SWEEPS = int(os.environ.get("GHE_MAX_SWEEPS", "8"))
# A sweep that has not come back by now is abandoned so the ones behind it can be read. `fetch`
# gives up at 30s on its own, which is fifteen windows.
SWEEP_DEADLINE = float(os.environ.get("GHE_SWEEP_DEADLINE", "10"))
# How closely the loop watches for a sweep to come back. Small, because the whole point is that
# the period between sweeps is the pace and not the pace rounded up to something coarser.
TICK = float(os.environ.get("GHE_TICK", "0.05"))
MAX_INTERVAL = float(os.environ.get("GHE_MAX_INTERVAL", "60"))
FLUSH_SECONDS = float(os.environ.get("GHE_FLUSH_SECONDS", "300"))
FLUSH_EVENTS = int(os.environ.get("GHE_FLUSH_EVENTS", "20000"))
SEEN_MAX = int(os.environ.get("GHE_SEEN_MAX", "200000"))
INSERT = os.environ["GHE_INSERT"]
STATS = os.environ.get("GHE_STATS", "")
SEED = os.environ.get("GHE_SEED", "")
TOKENS = [t for t in os.environ.get("GITHUB_TOKENS", "").replace(",", " ").split() if t]
# The clickhouse_github App, whose installation token has its own REST pool. Its GraphQL pool,
# which clickhouse_github spends, is separate and untouched by this.
APP_ID = os.environ.get("GHE_APP_ID", os.environ.get("CLICKHOUSE_GITHUB_APP_ID", ""))
APP_KEY = os.environ.get("GHE_APP_KEY_FILE", os.environ.get("CLICKHOUSE_GITHUB_APP_KEY", ""))
APP_ORG = os.environ.get("GHE_APP_ORG", "ClickHouse")
# Requests an hour of the App's REST pool left for anything else that uses the installation.
APP_RESERVE = int(os.environ.get("GHE_APP_RESERVE", "500"))


def log(msg):
    # Never let logging be the thing that kills the collector. stderr here is a pipe to a `tee`
    # that is a sibling process, and when the whole process group is signalled that tee can go
    # first: the write then raises, and on the way out that is precisely the moment the buffered
    # events still need writing. Losing a log line is free; losing the buffer is not.
    try:
        sys.stderr.write("%s collect: %s\n"
                         % (time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()), msg))
        sys.stderr.flush()
    except Exception:
        pass


class AppToken:
    """An installation token of a GitHub App, kept fresh off the main loop.

    An installation token lasts an hour. Minting one is two requests signed with the App's key
    (they spend no installation quota) and takes up to a second, which is two sweeps - so it is
    never done in the loop. The first token is minted at startup; after that a thread replaces
    it ten minutes before it expires, and the loop only ever reads the current one. If a refresh
    fails the old token stays in use, and the thread tries again a minute later.
    """

    def __init__(self, app_id, key_file, org):
        self.app_id, self.key_file, self.org = app_id, key_file, org
        self.token, self.expires = None, 0.0
        self.refreshing = False
        self.lock = threading.Lock()

    def _jwt(self):
        import base64
        from cryptography.hazmat.primitives import hashes, serialization
        from cryptography.hazmat.primitives.asymmetric import padding

        def b64(b):
            return base64.urlsafe_b64encode(b).rstrip(b"=")
        now = int(time.time())
        head = b64(json.dumps({"alg": "RS256", "typ": "JWT"}).encode())
        body = b64(json.dumps({"iat": now - 60, "exp": now + 540, "iss": self.app_id}).encode())
        with open(self.key_file, "rb") as f:
            key = serialization.load_pem_private_key(f.read(), password=None)
        sig = key.sign(head + b"." + body, padding.PKCS1v15(), hashes.SHA256())
        return (head + b"." + body + b"." + b64(sig)).decode()

    def _call(self, method, path, jwt):
        req = urllib.request.Request("https://api.github.com" + path, method=method, headers={
            "Authorization": "Bearer " + jwt, "Accept": "application/vnd.github+json",
            "X-GitHub-Api-Version": "2022-11-28",
            "User-Agent": "clickhouse-datasets-github-events"})
        with urllib.request.urlopen(req, timeout=30) as r:
            return json.loads(r.read().decode("utf-8"))

    def mint(self):
        try:
            jwt = self._jwt()
            inst = self._call("GET", "/orgs/%s/installation" % self.org, jwt)
            r = self._call("POST", "/app/installations/%s/access_tokens" % inst["id"], jwt)
            expires = calendar.timegm(time.strptime(r["expires_at"], "%Y-%m-%dT%H:%M:%SZ"))
            with self.lock:
                self.token, self.expires = r["token"], expires
            log("installation token for app %s, installation %s, expires %s"
                % (self.app_id, inst["id"], r["expires_at"]))
            return True
        except Exception as e:
            log("could not mint an installation token for app %s: %s" % (self.app_id, e))
            return False

    def get(self):
        """The current token, or None if there is no valid one; starts a refresh when it is due."""
        now = time.time()
        if now > self.expires - 600 and not self.refreshing:
            self.refreshing = True
            threading.Thread(target=self._refresh, daemon=True).start()
        with self.lock:
            return self.token if now < self.expires - 30 else None

    def _refresh(self):
        if not self.mint():
            time.sleep(60)                                   # `refreshing` stays set meanwhile
        self.refreshing = False


class Budget:
    """What one credential is allowed to spend, straight from the response headers.

    The limit is the only thing that bounds the poll rate, so it is tracked rather than assumed:
    every response carries x-ratelimit-remaining and x-ratelimit-reset, and the interval is held
    at whatever spreads what is left over the time left. Exhausting the hour would mean a gap of
    up to an hour, which is far worse than polling slightly slower.
    """

    def __init__(self, token, app=None, reserve=0):
        self._token = token
        self.app = app                                       # an AppToken, or None
        self.reserve = reserve                               # requests an hour left untouched
        self.limit = 15000 if app else 60 if token is None else 5000
        self.remaining = self.limit
        self.reset = time.time() + 3600
        self.blocked_until = 0.0                             # a 403 that asked us to stop
        self.next_ok = 0.0                                   # this credential's own pace

    @property
    def token(self):
        return self.app.get() if self.app else self._token

    def spendable(self):
        """What is left to spend, less what is held back for other users of the credential."""
        return max(0, self.remaining - self.reserve)

    def roll(self):
        """A quota window that has passed has refilled, whether or not we have asked since."""
        if time.time() >= self.reset:
            self.reset = time.time() + 3600
            self.remaining = self.limit

    def usable(self):
        self.roll()
        return (time.time() >= self.blocked_until and self.spendable() > 0
                and (self.app is None or self.token is not None))

    def take(self):
        """Book a request against this credential and push its turn back by what it can afford.

        `next_ok` accumulates rather than being set from now, so a sweep may take three requests
        from one credential at once and simply owes three spacings for them. Spacing each
        credential by its own `remaining / time left` is what lets credentials of very different
        sizes share one rotation: a 5,000-an-hour token comes round about eighty times for each
        turn a 60-an-hour one gets, which is the ratio of what they can afford.
        """
        self.remaining = max(0, self.remaining - 1)
        self.next_ok = max(time.time(), self.next_ok) + self.seconds_per_request()

    def observe(self, headers, status=200):
        try:
            self.remaining = int(headers.get("x-ratelimit-remaining", self.remaining))
            self.reset = float(headers.get("x-ratelimit-reset", self.reset))
        except (TypeError, ValueError):
            pass
        # `x-ratelimit-limit: 60` ON A 200 IS A SMALL TOKEN, NOT AN IGNORED ONE.
        #
        # This code used to set such a credential aside until its reset, on the reading that 60 is
        # the anonymous per-IP allowance and so the token was being ignored after tripping a
        # secondary limit. That was wrong, and it cost most of the collector's throughput: nine of
        # the ten tokens report 60 permanently. Verified on 2026-11-22 by probing /rate_limit from
        # two different hosts - same nine, same number, same answer - while /user returned 200 and
        # the right login for all ten. The nine are bot accounts created in one batch in June
        # 2024; GitHub holds an account in that state to the unauthenticated rate. It is a
        # property of the account, not of how we query it, and no amount of backing off changes
        # it.
        #
        # So the limit is simply recorded. A credential worth 60 requests an hour is still worth
        # 60 requests an hour, and `take` paces it to one a minute instead of discarding it.
        try:
            limit = int(headers.get("x-ratelimit-limit", 0))
        except (TypeError, ValueError):
            limit = 0
        if limit:
            self.limit = limit
        retry = headers.get("retry-after")
        if retry:
            try:
                self.blocked_until = max(self.blocked_until, time.time() + float(retry))
            except (TypeError, ValueError):
                pass
        elif status in (403, 429) and not self.remaining:
            self.blocked_until = max(self.blocked_until, self.reset)

    def seconds_per_request(self):
        """How long this credential has to wait between requests.

        What is left spread over the time left - but never faster than the credential's own
        hourly allowance, because `remaining / time left` turns into nonsense as the reset comes
        up. A 60-an-hour token with 59 requests left and ten seconds to go is entitled, on that
        formula alone, to six requests a second; nine of them together claimed fifty, the pool
        pace collapsed to its floor, and the collector spent an hour's quota in twenty minutes.
        A continuous poller wants the sustained rate, not the sprint.
        """
        left = max(1.0, self.reset - time.time())
        return max(3600.0 / max(1, self.limit - self.reserve), left / max(1, self.spendable()))


def pick(budgets):
    """The credential that has been waiting longest for its turn, or None if all are spent."""
    ready = [b for b in budgets if b.usable()]
    return min(ready, key=lambda b: b.next_ok) if ready else None


def pool_seconds_per_request(budgets):
    """The pace the whole pool can sustain, not the pace one credential can.

    Each credential can spend `remaining` requests before its own reset, so it supports
    `remaining / time_left` requests a second, and the pool supports the sum of those.

    It matters because a sweep costs three requests and the window turns over in a little over
    two seconds, so keeping up asks for around 5,000 requests an hour. The pool here is one token
    at 5,000 an hour and nine at 60 - 5,540 in all, which is enough at night and slightly short of
    the daily peak. Both earlier versions of this gave most of that away: pacing on a single
    budget held the whole pool to one token's rate, and setting the nine small ones aside as
    throttled held it to a fifth of even that.
    """
    usable = [b for b in budgets if time.time() >= b.blocked_until] or budgets
    rate = sum(1.0 / b.seconds_per_request() for b in usable)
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


def fetch(page, etag, token):
    """One conditional GET. Returns (status, events, headers).

    Takes a token rather than a Budget because the pages of a cycle are fetched concurrently and
    the budget is updated once, afterwards, in the main thread.
    """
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
    if token:
        req.add_header("Authorization", "Bearer " + token)
    if etag:
        req.add_header("If-None-Match", etag)
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            return r.status, json.loads(r.read().decode("utf-8")), r.headers
    except urllib.error.HTTPError as e:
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


# Set by SIGTERM/SIGINT so the loop can finish the cycle it is in, write out what it has
# buffered, and only then go. A collector killed mid-buffer loses up to FLUSH_SECONDS of events,
# and those events are gone for good - the endpoint only offers the last 300, which is two
# seconds of stream, so there is nothing to go back for. Restarts are routine, so the shutdown
# has to be clean.
_stopping = False


def _stop(signum, frame):
    global _stopping
    _stopping = True


def main():
    signal.signal(signal.SIGTERM, _stop)
    signal.signal(signal.SIGINT, _stop)
    # Same reason as the try in log(): a dead reader on stderr must not take the process down
    # before the buffer is written.
    signal.signal(signal.SIGPIPE, signal.SIG_IGN)
    budgets = [Budget(t) for t in TOKENS]
    if APP_ID and APP_KEY:
        app = AppToken(APP_ID, APP_KEY, APP_ORG)
        if app.mint():
            budgets.append(Budget(None, app=app, reserve=APP_RESERVE))
        else:
            log("going on without the App; restart the collector once the App key works")
    authenticated = bool(budgets)
    budgets = budgets or [Budget(None)]
    log("%d credential(s)%s; %s" % (len(budgets), " including the App" if any(b.app for b in budgets) else "",
                                    "authenticated" if authenticated else
                                    "UNAUTHENTICATED - 60 requests an hour, expect to capture a few percent"))
    seen = collections.OrderedDict()
    seed_seen(seen)
    etags = {}
    batch = []
    interval = MIN_INTERVAL if authenticated else 60.0
    last_flush = time.time()
    stat = collections.Counter()
    stat_minute = int(time.time() // 60)
    pages = 3                                                # until the first Link header says

    # One executor for the life of the process. A sweep sends its pages together and waits for
    # all of them, so it never needs more threads than there are pages.
    pool = concurrent.futures.ThreadPoolExecutor(max_workers=MAX_PAGES * MAX_SWEEPS)
    pending = collections.deque()                            # sweeps on the wire, in issue order
    next_sweep_at = time.time()
    pace = MIN_INTERVAL
    stat_sweeps = 0                                          # the first sweep has nothing to
                                                             # overlap with and is not a loss

    while True:
        now = time.time()

        # WHY THE WHOLE WINDOW AT ONCE, AND WHY THE NEXT SWEEP DOES NOT WAIT FOR THIS ONE.
        #
        # Measured against the live endpoint on 2026-11-22, because none of this is guessable:
        #
        # * Page 1 does not drift forwards, it jumps. Fetch it repeatedly and it holds exactly
        #   the same hundred events for about a second and then replaces every one of them. Two
        #   page 1s either match completely or share nothing at all - there is no in between. So
        #   page 1 alone can never show an overlap, and an overlap is the only proof available
        #   that nothing fell through.
        # * Fetched serially, the three pages returned 204 distinct events between them: the feed
        #   moves under the pagination while the requests are walking it, and pages 2 and 3 come
        #   back over ground page 1 already gave us. Fetched concurrently they returned 297 to
        #   299 of 300. A sweep has to be simultaneous to be worth three requests.
        # * Sweeps two seconds apart overlapped by 24 to 63 events out of 300, which puts the
        #   stream at about 128 events a second. The window is 300 events, so what a sweep has to
        #   beat is 300 / 128 = 2.3 seconds between one sweep and the next.
        #
        # That last number is why sweeps overlap on the wire. A sweep takes 1.4s to 1.8s and
        # occasionally much longer, so waiting for one before starting the next makes the period
        # pace + however long the sweep took, and every excursion past 2.3s is events lost for
        # good. Issuing on the pace and reading sweeps in issue order makes the period the pace
        # and nothing else: measured over a minute, a quarter of the sweeps lost ground when the
        # loop waited, and the arithmetic says none of them should have.
        #
        # Reading in issue order is what keeps the overlap honest. Out of order, the later sweep
        # is read first, every event in it is new because the sweep that covered them has not
        # been read yet, and a perfectly healthy poll looks like a total loss.
        want = min(pages, MAX_PAGES)
        if now >= next_sweep_at and len(pending) < MAX_SWEEPS:
            pace = max(interval, pool_seconds_per_request(budgets) * want)
            issued = []
            for pg in range(1, want + 1):
                budget = pick(budgets)
                if budget is None:
                    stat["no_credential"] += 1
                    break
                budget.take()
                issued.append((pg, budget, pool.submit(fetch, pg, etags.get(pg), budget.token)))
            if issued:
                pending.append((now, issued))
            # Never before the credentials themselves are ready. `pace` is an average over the
            # pool; `next_ok` is the hard floor each credential sets for itself, and respecting
            # it is what stops a fast patch from spending the hour's quota in twenty minutes and
            # then leaving the stream unwatched until the reset.
            ready_at = min((b.next_ok for b in budgets if b.usable()), default=now)
            next_sweep_at = max(now + pace, ready_at)

        # Read the oldest sweep once all of its pages are in - or give up on it, so that one
        # request hanging on a dead socket cannot stop the sweeps behind it from being read.
        if not pending:
            if _stopping:
                break
            time.sleep(TICK)
            continue
        sweep_started, issued = pending[0]
        if not all(fut.done() for _, _, fut in issued):
            if time.time() - sweep_started < SWEEP_DEADLINE:
                time.sleep(TICK)
                if not (_stopping or (batch and time.time() - last_flush >= FLUSH_SECONDS)
                        or int(time.time() // 60) != stat_minute):
                    continue
                sweep_started = None                         # housekeeping only, no sweep to read
            else:
                log("abandoning a sweep that did not come back in %.0fs" % SWEEP_DEADLINE)
                pending.popleft()
                stat["abandoned"] += 1
                continue

        new_here = overlap_here = seen_here = 0
        deepest = 0
        if sweep_started is not None:
            pending.popleft()
            # Always in page order - page 1, the newest hundred, first - so that two runs over
            # the same sweep count the same new and the same overlap. Which direction it goes in
            # does not matter; that it is fixed does.
            for pg, budget, fut in issued:
                try:
                    status, events, headers = fut.result()
                except Exception as e:
                    log("page %d: %s" % (pg, e))
                    continue
                if headers:
                    budget.observe(headers, status)
                deepest = max(deepest, pg)
                stat["deepest"] = max(stat["deepest"], pg)
                stat["requests"] += 1
                if status == 401:
                    stat["unauthorized"] += 1
                stat["http_%d" % (status if status in (200, 304) else 0 if status == 0 else 4)] += 1
                if status == 304:
                    continue
                if status == 422:
                    if pages > pg - 1:
                        log("page %d is past the server's pagination limit; capping at %d"
                            % (pg, pg - 1))
                    pages = max(1, pg - 1)
                    continue
                if status != 200:
                    continue
                etags[pg] = headers.get("ETag")
                if pg == 1:
                    seen_last = last_page(headers)
                    if seen_last and seen_last != pages:
                        log("the API now offers %d pages (was %d)" % (seen_last, pages))
                        pages = seen_last
                for e in events:
                    i = e.get("id")
                    if i is None or i in seen:
                        overlap_here += 1
                        continue
                    seen[i] = None
                    # The dedup set is ordered by first sight, so the oldest id is the first one
                    # out. Without this it only grows - about half a million ids an hour at the
                    # measured rate - and a collector meant to run for months eventually eats the
                    # machine. SEEN_MAX has been in the file since the first version and was
                    # never applied to anything; 200,000 is twenty-odd minutes of stream against
                    # an endpoint that only ever offers the last 300 events.
                    if len(seen) > SEEN_MAX:
                        seen.popitem(last=False)
                    batch.append(json.dumps(e, separators=(",", ":")))
                    new_here += 1
                seen_here += len(events)
                stat["events_seen"] += len(events)

            stat["cycles"] += 1
            stat_sweeps += 1
            stat["events_new"] += new_here
            stat["overlap"] += overlap_here
            # A sweep with nothing in common with the one before it is the one unambiguous
            # failure: the window turned over completely while we were away, and whatever was in
            # it between the two sweeps is gone - the endpoint offers no way back. Anything else
            # is a matter of how much margin is left, and the margin is the overlap.
            if seen_here and not overlap_here and stat_sweeps > 1:
                stat["lost_ground"] += 1
                interval = max(MIN_INTERVAL, interval / 2)
            elif seen_here and overlap_here < seen_here * 0.05:
                interval = max(MIN_INTERVAL, interval * 0.8)
            elif seen_here and overlap_here > seen_here * 0.5:
                interval = min(MAX_INTERVAL, interval * 1.1)
            stat["sweep_ms"] = int((time.time() - sweep_started) * 1000)

        now = time.time()
        if batch and (_stopping or len(batch) >= FLUSH_EVENTS or now - last_flush >= FLUSH_SECONDS):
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
                sum(b.remaining for b in budgets), int(pace * 1000),
                # A token that is rejected is not authentication, whatever the config says.
                1 if authenticated and not stat["unauthorized"] else 0))
            if STATS:
                pipe(STATS, line + "\n", "stats")
            log("%d new, %d overlap, %d requests, %d sweeps that lost ground, pace %.2fs, "
                "last sweep %dms, quota %d"
                % (stat["events_new"], stat["overlap"], stat["requests"],
                   stat["lost_ground"], pace, stat["sweep_ms"],
                   sum(b.remaining for b in budgets)))
            stat = collections.Counter()
            stat_minute = minute

        if _stopping:
            break

        if sweep_started is None:                            # nothing was read this time round
            time.sleep(TICK)

    # The last flush. A collector killed mid-buffer loses up to FLUSH_SECONDS of events and
    # those events are gone for good - the endpoint only offers the last 300, which is two
    # seconds of stream, so there is nothing to go back for. Restarts are routine.
    if batch and pipe(INSERT, "\n".join(batch) + "\n", "insert"):
        log("stopping; wrote the last %d event(s)" % len(batch))
    else:
        log("stopping; %d event(s) lost with the buffer" % len(batch))


if __name__ == "__main__":
    main()
