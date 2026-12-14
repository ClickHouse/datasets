#!/usr/bin/env python3
"""Crawls the public repositories of a GitHub organization through the GraphQL API and writes
JSONEachRow files for the clickhouse_github_* tables.

    collect.py crawl --full [--repos a,b]     backfill: every thread of every repository, resumable
    collect.py crawl                          one incremental pass: what webhooks named, what search
                                              finds changed since the last pass, re-reads for reactions
    collect.py users                          refresh the profiles of the people seen
    collect.py webhooks < deliveries.jsonl    turn webhook deliveries into events and dirty threads

Environment:
    CHG_ORG          organization (default ClickHouse)
    CHG_SPOOL        directory for output files; a finished file is renamed to <table>.<n>.ready
    CHG_STATE        sqlite file with the crawler's memory (cursors, watermarks, users seen)
    CHG_APP_ID, CHG_APP_KEY_FILE   GitHub App credentials (preferred), or
    CHG_TOKEN        a token; failing that the first GITHUB_TOKENS entry with a 5,000 limit
    CHG_CONCURRENCY  parallel requests (default 3)
    CHG_RATE_RESERVE GraphQL points per hour to leave unused (default 1000 on a token, 100 on the App)
    CHG_DIRTY        file of "repo<TAB>number" lines to refetch in this pass (from webhooks)

The model. Everything below a repository is read as a tree of connections: the repository's
issues, an issue's timeline, a review's comments, a comment's reactions and edit history. Each
page of a connection is a task. Tasks are batched into one query as aliased node(id:) lookups,
because GraphQL charges a nested connection by its `first` times the number of parents asked for,
not by what it returns: nesting reactions(first: 100) under timelineItems(first: 100) costs a
hundred times more than asking for the reactions of a hundred comments in one flat query.

An issue, pull request or discussion is a thread. When every task of a thread has finished
without error, the crawler writes a row to clickhouse_github_threads with the ids of every comment
and reaction it saw. Comparing that against the tables is how deletions are found (lib.sh,
reconcile): the API shows what exists, never what was removed.
"""
import base64
import collections
import concurrent.futures
import datetime
import http.client
import json
import os
import random
import re
import sqlite3
import sys
import threading
import time
import urllib.error
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
ORG = os.environ.get("CHG_ORG", "ClickHouse")
SPOOL = os.environ.get("CHG_SPOOL", "spool")
STATE = os.environ.get("CHG_STATE", "state.sqlite")
CONCURRENCY = int(os.environ.get("CHG_CONCURRENCY", "3"))
# points left untouched each hour: a personal token may be shared with other systems, the App is ours
RESERVE = int(os.environ.get("CHG_RATE_RESERVE", "100" if os.environ.get("CHG_APP_ID") else "1000"))
API = "https://api.github.com"
UA = "clickhouse-datasets-github-collector"


def log(*a):
    print(time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()), "[collect]", *a, file=sys.stderr, flush=True)


def now_iso():
    return datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%d %H:%M:%S.%f")[:-3]


def parse_time(s):
    return datetime.datetime.fromisoformat(s.replace("Z", "+00:00")) if s else None


################################################################################
# Credentials
################################################################################

class Token:
    """An installation token of the GitHub App when configured, else a personal token.

    The App's installation token is preferred because its rate limit is its own (5,000 points an
    hour and more for a large organization) instead of a share of a token other collectors use.
    """

    def __init__(self):
        self.app_id = os.environ.get("CHG_APP_ID")
        self.key_file = os.environ.get("CHG_APP_KEY_FILE")
        self.token = os.environ.get("CHG_TOKEN")
        self.expires = 0
        self.lock = threading.Lock()
        self.kind = "app" if self.app_id and self.key_file else "token"
        if self.kind == "token" and not self.token:
            self.token = self._pick_pat()

    @staticmethod
    def _pick_pat():
        for t in re.split(r"[\s,]+", os.environ.get("GITHUB_TOKENS", "")):
            if not t:
                continue
            req = urllib.request.Request(API + "/graphql", json.dumps({"query": "{rateLimit{limit}}"}).encode(),
                                         {"Authorization": "bearer " + t, "User-Agent": UA})
            try:
                r = json.load(urllib.request.urlopen(req, timeout=30))
                if r["data"]["rateLimit"]["limit"] >= 5000:
                    return t
            except Exception:
                continue
        raise SystemExit("no GitHub credentials: set CHG_APP_ID + CHG_APP_KEY_FILE, CHG_TOKEN or GITHUB_TOKENS")

    def _jwt(self):
        from cryptography.hazmat.primitives import hashes, serialization
        from cryptography.hazmat.primitives.asymmetric import padding

        def b64(b):
            return base64.urlsafe_b64encode(b).rstrip(b"=")
        now = int(time.time())
        head = b64(json.dumps({"alg": "RS256", "typ": "JWT"}).encode())
        body = b64(json.dumps({"iat": now - 60, "exp": now + 540, "iss": self.app_id}).encode())
        key = serialization.load_pem_private_key(open(self.key_file, "rb").read(), password=None)
        sig = key.sign(head + b"." + body, padding.PKCS1v15(), hashes.SHA256())
        return (head + b"." + body + b"." + b64(sig)).decode()

    def _rest(self, method, path, auth):
        req = urllib.request.Request(API + path, method=method, headers={
            "Authorization": auth, "Accept": "application/vnd.github+json", "User-Agent": UA})
        return json.load(urllib.request.urlopen(req, timeout=60))

    def get(self):
        if self.kind == "token":
            return self.token
        with self.lock:
            if time.time() > self.expires - 600:
                jwt = "Bearer " + self._jwt()
                inst = self._rest("GET", f"/orgs/{ORG}/installation", jwt)
                r = self._rest("POST", f"/app/installations/{inst['id']}/access_tokens", jwt)
                self.token = r["token"]
                self.expires = parse_time(r["expires_at"]).timestamp()
                log(f"installation token for app {self.app_id}, installation {inst['id']}, expires {r['expires_at']}")
            return self.token


################################################################################
# GraphQL
################################################################################

FRAGMENTS_TEXT = open(os.path.join(HERE, "fragments.graphql")).read()
FRAGMENTS = {m.group(1): m.group(0) for m in re.finditer(r"fragment (F_\w+) on \w+ \{.*?\n\}\n", FRAGMENTS_TEXT, re.S)}
_closure_cache = {}


def with_fragments(q):
    """The query plus exactly the fragments it uses: GraphQL rejects unused ones."""
    roots = frozenset(re.findall(r"\.\.\.(F_\w+)", q))
    if roots not in _closure_cache:
        need, todo = set(), set(roots)
        while todo:
            f = todo.pop()
            if f not in need:
                need.add(f)
                todo |= set(re.findall(r"\.\.\.(F_\w+)", FRAGMENTS[f]))
        _closure_cache[roots] = "\n".join(FRAGMENTS[f] for f in sorted(need))
    return q + "\n" + _closure_cache[roots]


class RetryLater(Exception):
    pass


class GitHub:
    def __init__(self):
        self.token = Token()
        self.lock = threading.Lock()
        self.remaining = None
        self.reset_at = 0
        self.cost = 0
        self.requests = 0
        self.errors = 0
        self.throttled_until = 0

    def graphql(self, query):
        """Returns (data, errors). Retries transport failures, 502s, and secondary limits."""
        q = query.rstrip()
        assert q.endswith("}")
        body = json.dumps({"query": with_fragments(q[:-1] + " rateLimit { cost remaining resetAt } }")}).encode()
        delay = 5
        for attempt in range(8):
            wait = self.throttled_until - time.time()
            if wait > 0:
                time.sleep(wait)
            with self.lock:
                if self.remaining is not None and self.remaining < RESERVE and time.time() < self.reset_at:
                    pause = self.reset_at - time.time() + 5
                else:
                    pause = 0
            if pause > 0:
                log(f"rate limit nearly spent ({self.remaining} left); sleeping {pause:.0f}s until reset")
                time.sleep(pause)
                with self.lock:
                    self.remaining = None
            req = urllib.request.Request(API + "/graphql", body, {
                "Authorization": "bearer " + self.token.get(), "User-Agent": UA,
                "GraphQL-Features": "sub_issues,issue_types"})
            try:
                with urllib.request.urlopen(req, timeout=120) as resp:
                    r = json.load(resp)
            except urllib.error.HTTPError as e:
                text = e.read()[:300].decode(errors="replace")
                ra = e.headers.get("retry-after")
                if e.code in (403, 429) and (ra or "secondary" in text.lower() or "rate limit" in text.lower()):
                    pause = int(ra) if ra else 60
                    log(f"HTTP {e.code} rate limited ({text[:120]!r}); pausing {pause}s")
                    self.throttled_until = time.time() + pause
                    continue
                if e.code in (502, 503, 504, 500):
                    log(f"HTTP {e.code} on attempt {attempt + 1}; retrying in {delay}s")
                    time.sleep(delay + random.random())
                    delay = min(delay * 2, 120)
                    if e.code in (502, 504) and attempt >= 1:
                        raise RetryLater("502 repeatedly - the query is probably too heavy")
                    continue
                raise RuntimeError(f"HTTP {e.code}: {text}")
            # OSError covers URLError, timeouts, resets and TLS errors; HTTPException a body cut off
            # mid-read (IncompleteRead ended the first update pass on 2026-12-14) and a server
            # that hung up. All of them are worth another attempt.
            except (OSError, http.client.HTTPException, json.JSONDecodeError) as e:
                log(f"transport error {e!r}; retrying in {delay}s")
                time.sleep(delay + random.random())
                delay = min(delay * 2, 120)
                continue
            data = r.get("data") or {}
            rl = data.pop("rateLimit", None)
            with self.lock:
                self.requests += 1
                if rl:
                    self.remaining = rl["remaining"]
                    self.reset_at = parse_time(rl["resetAt"]).timestamp()
                    self.cost += rl["cost"]
            errors = r.get("errors") or []
            if any(e.get("type") == "RATE_LIMITED" for e in errors):
                self.throttled_until = time.time() + 60
                continue
            return data, errors
        raise RetryLater("gave up after retries")


################################################################################
# Output
################################################################################

class Spool:
    """JSONEachRow files per table. A file is written as .part and renamed to .ready when closed,
    so the inserting side never sees half a file."""

    def __init__(self, directory, rotate_seconds=120):
        self.dir = directory
        os.makedirs(directory, exist_ok=True)
        self.files = {}
        self.opened = time.time()
        self.rotate = rotate_seconds
        self.lock = threading.Lock()
        self.seq = 0
        self.counts = collections.Counter()

    def write(self, table, row):
        line = json.dumps(row, ensure_ascii=False, separators=(",", ":")) + "\n"
        with self.lock:
            f = self.files.get(table)
            if f is None:
                self.seq += 1
                name = os.path.join(self.dir, f"{table}.{int(time.time())}.{os.getpid()}.{self.seq}")
                f = self.files[table] = (open(name + ".part", "w"), name)
            f[0].write(line)
            self.counts[table] += 1

    def flush(self, force=False):
        with self.lock:
            if not force and time.time() - self.opened < self.rotate:
                return
            for fh, name in self.files.values():
                fh.close()
                os.rename(name + ".part", name + ".ready")
            self.files = {}
            self.opened = time.time()


################################################################################
# State
################################################################################

class State:
    def __init__(self, path):
        self.db = sqlite3.connect(path, check_same_thread=False, isolation_level=None)
        self.lock = threading.Lock()
        self.db.executescript("""
            CREATE TABLE IF NOT EXISTS kv (k TEXT PRIMARY KEY, v TEXT);
            CREATE TABLE IF NOT EXISTS users (id TEXT PRIMARY KEY, login TEXT, type TEXT,
                                              seen_at REAL, fetched_at REAL DEFAULT 0, gone INTEGER DEFAULT 0);
            -- every thread read completely, with the updatedAt it had: a search hit that is not
            -- newer than this is skipped, and re-reads pick from here
            CREATE TABLE IF NOT EXISTS threads_seen (id TEXT PRIMARY KEY, repo TEXT, number INTEGER,
                                                     type TEXT, updated_at TEXT, read_at REAL);
        """)

    def get(self, k, default=None):
        with self.lock:
            r = self.db.execute("SELECT v FROM kv WHERE k = ?", (k,)).fetchone()
        return json.loads(r[0]) if r else default

    def set(self, k, v):
        with self.lock:
            self.db.execute("INSERT OR REPLACE INTO kv VALUES (?, ?)", (k, json.dumps(v)))

    def delete(self, k):
        with self.lock:
            self.db.execute("DELETE FROM kv WHERE k = ?", (k,))

    def saw_users(self, users):
        if not users:
            return
        t = time.time()
        with self.lock:
            self.db.execute("BEGIN")
            self.db.executemany(
                "INSERT INTO users (id, login, type, seen_at) VALUES (?, ?, ?, ?) "
                "ON CONFLICT(id) DO UPDATE SET seen_at = excluded.seen_at, login = excluded.login",
                [(i, l, ty, t) for i, (l, ty) in users.items()])
            self.db.execute("COMMIT")


################################################################################
# What to read under what
################################################################################

REACTABLE = {"Issue", "PullRequest", "IssueComment", "PullRequestReview", "PullRequestReviewComment",
             "Discussion", "DiscussionComment", "CommitComment", "Release"}
EDITABLE = {"Issue", "PullRequest", "IssueComment", "PullRequestReview", "PullRequestReviewComment",
            "Discussion", "DiscussionComment", "CommitComment"}
THREAD_TYPES = {"Issue", "PullRequest", "Discussion"}
COMMENT_TYPES = {"IssueComment", "PullRequestReview", "PullRequestReviewComment", "DiscussionComment", "CommitComment"}

PAGE = "pageInfo { hasNextPage endCursor }"
# (parent type, connection) -> (arguments, selection, page size, weight). Weight is how many of
# these fit one request: timelines are heavy (each item carries a lot), the rest are tiny.
CONNECTIONS = {
    ("Organization", "repositories"): ("privacy: PUBLIC, orderBy: {field: NAME, direction: ASC}", "nodes { ...F_Repository }", 20, 1),
    ("Repository", "issues"): ("orderBy: {field: UPDATED_AT, direction: DESC}", "nodes { ...F_Issue }", 50, 1),
    ("Repository", "pullRequests"): ("orderBy: {field: UPDATED_AT, direction: DESC}", "nodes { ...F_PullRequest }", 50, 1),
    ("Repository", "discussions"): ("orderBy: {field: UPDATED_AT, direction: DESC}", "nodes { ...F_Discussion }", 50, 1),
    # 10: each release carries up to 50 assets inline; at 20 per page ClickHouse/ClickHouse answers
    # thousands of RESOURCE_LIMITS_EXCEEDED errors (2026-12-13), at 10 none
    ("Repository", "releases"): ("orderBy: {field: CREATED_AT, direction: DESC}", "nodes { ...F_Release }", 10, 2),
    ("Repository", "labels"): ("", "nodes { ...F_Label }", 100, 10),
    ("Repository", "milestones"): ("", "nodes { ...F_Milestone }", 100, 10),
    ("Repository", "commitComments"): ("", "nodes { ...F_CommitComment }", 100, 2),
    ("Repository", "stargazers"): ("orderBy: {field: STARRED_AT, direction: DESC}",
                                   "edges { starredAt node { __typename id login } }", 100, 10),
    ("Repository", "forks"): ("orderBy: {field: CREATED_AT, direction: DESC}",
                              "nodes { __typename id nameWithOwner createdAt owner { __typename id login } }", 100, 10),
    ("Issue", "timelineItems"): ("", "nodes { ...F_IssueTimelineItems }", 100, 3),
    ("PullRequest", "timelineItems"): ("", "nodes { ...F_PullRequestTimelineItems }", 100, 1),
    ("PullRequest", "reviewThreads"): ("", "nodes { ...F_PullRequestReviewThread }", 50, 4),
    ("PullRequestReviewThread", "comments"): ("", "nodes { id }", 100, 20),
    ("PullRequestReview", "comments"): ("", "nodes { ...F_PullRequestReviewComment }", 100, 5),
    ("Discussion", "comments"): ("", "nodes { ...F_DiscussionComment }", 50, 4),
    ("DiscussionComment", "replies"): ("", "nodes { ...F_DiscussionComment }", 50, 4),
    ("Release", "releaseAssets"): ("", "nodes { ...F_ReleaseAsset }", 100, 10),
}
for _t in REACTABLE:
    CONNECTIONS[(_t, "reactions")] = ("", "nodes { ...F_Reaction }", 100, 20)
for _t in EDITABLE:
    # an issue or PR body revision is a full copy, and the CI bot rewrites PR bodies dozens of times
    CONNECTIONS[(_t, "userContentEdits")] = (("", "nodes { ...F_UserContentEdit }", 50, 3) if _t in THREAD_TYPES
                                            else ("", "nodes { ...F_UserContentEdit }", 100, 10))
for _t in ("Issue", "PullRequest", "Discussion"):
    CONNECTIONS.setdefault((_t, "labels"), ("", "nodes { id name color description }", 100, 20))
for _t in ("Issue", "PullRequest"):
    CONNECTIONS[(_t, "assignees")] = ("", "nodes { __typename id login }", 100, 20)
BATCH_WEIGHT = 20  # weight units per request


class Task:
    __slots__ = ("parent_id", "parent_type", "conn", "cursor", "ctx", "first", "solo")

    def __init__(self, parent_id, parent_type, conn, cursor, ctx, first=None):
        self.parent_id, self.parent_type, self.conn, self.cursor, self.ctx = parent_id, parent_type, conn, cursor, ctx
        self.first = first
        self.solo = False  # set when a batch it was in failed: it then runs in a request of its own

    def selection(self):
        args, sel, first, _ = CONNECTIONS[(self.parent_type, self.conn)]
        a = [f"first: {self.first or first}"]
        if self.cursor:
            a.append(f"after: {json.dumps(self.cursor)}")
        if args:
            a.append(args)
        return f"... on {self.parent_type} {{ c: {self.conn}({', '.join(a)}) {{ totalCount {PAGE} {sel} }} }}"


class Thread:
    """Bookkeeping for one issue/PR/discussion while its tasks run."""
    __slots__ = ("repo", "number", "type", "id", "pending", "failed", "comments", "reactions", "started",
                 "updated_at")

    def __init__(self, repo, number, type_, id_, updated_at=""):
        self.repo, self.number, self.type, self.id = repo, number, type_, id_
        self.updated_at = updated_at
        self.pending = 0
        self.failed = False
        self.comments = set()
        self.reactions = set()
        self.started = now_iso()


################################################################################
# Rows
################################################################################

def login(a):
    return (a or {}).get("login") or ""


def actor_id(a):
    return (a or {}).get("id") or ""


def repo_of(n):
    r = n.get("repository") or {}
    return r.get("nameWithOwner") or ""


def reactions_map(n):
    return {g["content"]: g["reactors"]["totalCount"] for g in n.get("reactionGroups") or []
            if g.get("reactors", {}).get("totalCount")}


def has_reactions(n):
    return any((g.get("reactors") or {}).get("totalCount") for g in n.get("reactionGroups") or [])


def ref_str(r):
    if not r or not r.get("number"):
        return ""
    return f"{(r.get('repository') or {}).get('nameWithOwner', '')}#{r['number']}"


def snake(name):
    return re.sub(r"(?<!^)(?=[A-Z])", "_", name).lower()


EVENT_NAMES = {"IssueComment": "commented", "PullRequestReview": "reviewed", "PullRequestCommit": "committed",
               "PullRequestReviewComment": "review_commented", "DiscussionComment": "commented",
               "CommitComment": "commit_commented"}
NOT_EVENTS = {"PullRequestReviewThread", "PullRequestRevisionMarker", "PullRequestCommitCommentThread"}


class Collector:
    def __init__(self, gh, spool, state):
        self.gh, self.spool, self.state = gh, spool, state
        self.observed = now_iso()
        self.users = {}
        self.pending_create = {}   # subject id -> event row waiting for the subject's edit history
        self.edits = collections.defaultdict(list)
        self.lock = threading.RLock()
        self.failures = 0            # requests that failed outright
        self.listing_failures = 0    # pages of a repository's lists that could not be read
        self.failed_threads = set()  # (repo, number) read incompletely: retried next pass
        self.fetched_threads = {}    # thread ids read in this pass, so a listing skips them
        self.seen_threads = []       # completed reads not yet saved to state

    # -- emitting -----------------------------------------------------------------------------

    def emit(self, table, row):
        row["observed_at"] = self.observed
        self.spool.write(table, row)

    def collect_users(self, obj):
        """Every actor anywhere in a node: authors, editors, reactors, assignees..."""
        stack = [obj]
        while stack:
            o = stack.pop()
            if isinstance(o, dict):
                if o.get("__typename") in ("User", "Bot", "Organization", "Mannequin") and o.get("id") and o.get("login"):
                    self.users[o["id"]] = (o["login"], o["__typename"])
                stack.extend(v for v in o.values() if isinstance(v, (dict, list)))
            elif isinstance(o, list):
                stack.extend(o)

    def event(self, ev_id, time_, type_, ctx, subject, actor=None, **cols):
        row = {"event_id": ev_id, "time": time_, "type": type_, "source": "api",
               "repo": ctx["repo"], "number": ctx.get("number") or 0,
               "subject_type": subject.get("__typename", ""), "subject_id": subject.get("id", ""),
               "actor": login(actor), "actor_id": actor_id(actor)}
        row.update(cols)
        return row

    # -- visiting nodes -----------------------------------------------------------------------

    def visit(self, n, ctx, parent=None, extra=None):
        """Emits the rows for one node and returns the tasks it needs."""
        if not n:
            return []
        t = n.get("__typename")
        self.collect_users(n)
        tasks = []
        th = ctx.get("thread")
        nid = n.get("id")

        def expand(conn, first=None, cursor=None):
            tasks.append(Task(nid, t, conn, cursor, ctx, first))

        if t == "Repository":
            self.emit("repos", self.repo_row(n))
            return []
        if t in THREAD_TYPES:
            self.emit("issues", self.issue_row(n))
            if t != "Discussion":
                expand("timelineItems")
            else:
                expand("comments")
                if n.get("answerChosenAt"):
                    self.emit("events", self.event(nid + ":answered", n["answerChosenAt"], "answered", ctx, n,
                                                   n.get("answerChosenBy"), ref=(n.get("answer") or {}).get("id", "")))
                if n.get("closedAt"):
                    self.emit("events", self.event(nid + ":closed", n["closedAt"], "closed", ctx, n, None,
                                                   state=n.get("stateReason") or ""))
            if t == "PullRequest":
                expand("reviewThreads")
            for conn in ("labels", "assignees"):
                c = n.get(conn)
                if c and c.get("pageInfo", {}).get("hasNextPage"):
                    expand(conn, cursor=c["pageInfo"]["endCursor"])
            self.creation(n, ctx, "opened", title=n.get("title", ""))
        elif t in COMMENT_TYPES:
            if th and t != "CommitComment":
                th.comments.add(nid)
            self.emit("comments", self.comment_row(n, ctx, extra))
            if t == "PullRequestReview":
                if (n.get("comments") or {}).get("totalCount"):
                    expand("comments")
                self.creation(n, ctx, "reviewed", time_field="submittedAt", state=n.get("state", ""),
                              commit_id=(n.get("commit") or {}).get("oid", ""))
            elif t == "DiscussionComment":
                if n.get("replyTo") is None:
                    expand("replies")
                self.creation(n, ctx, "commented")
            else:
                self.creation(n, ctx, EVENT_NAMES[t], commit_id=(n.get("commit") or {}).get("oid", ""))
        elif t == "Release":
            self.emit("releases", self.release_row(n, ctx))
            ra = n.get("releaseAssets") or {}
            if ra.get("pageInfo", {}).get("hasNextPage"):
                expand("releaseAssets", cursor=ra["pageInfo"]["endCursor"])
            self.emit("events", self.event(nid + ":released", n.get("publishedAt") or n.get("createdAt"), "released",
                                           ctx, n, n.get("author"), title=n.get("name") or "", ref=n.get("tagName") or ""))
        elif t == "ReleaseAsset":
            pass  # pages past the first 50 only; kept with the release's data
        elif t == "Label":
            self.emit("labels", {"repo": ctx["repo"], "id": nid, "name": n.get("name", ""), "color": n.get("color", ""),
                                 "description": n.get("description") or "", "is_default": n.get("isDefault") or False,
                                 "created_at": n.get("createdAt"), "updated_at": n.get("updatedAt")})
        elif t == "Milestone":
            self.emit("milestones", {"repo": ctx["repo"], "id": nid, "number": n.get("number") or 0,
                                     "title": n.get("title", ""), "description": n.get("description") or "",
                                     "state": n.get("state", ""), "due_on": n.get("dueOn"), "creator": login(n.get("creator")),
                                     "created_at": n.get("createdAt"), "updated_at": n.get("updatedAt"),
                                     "closed_at": n.get("closedAt")})
        elif t == "Reaction":
            subj = extra or {}
            if th:
                th.reactions.add(nid)
            self.emit("reactions", {"repo": ctx["repo"], "number": ctx.get("number") or 0, "id": nid,
                                    "subject_id": subj.get("id", ""), "subject_type": subj.get("type", ""),
                                    "content": n.get("content", ""), "user": login(n.get("user")),
                                    "user_id": actor_id(n.get("user")), "created_at": n.get("createdAt"), "removed": 0})
            self.emit("events", self.event(nid, n.get("createdAt"), "reacted", ctx,
                                           {"__typename": subj.get("type", ""), "id": subj.get("id", "")},
                                           n.get("user"), reaction=n.get("content", "")))
        elif t == "UserContentEdit":
            with self.lock:
                self.edits[extra["id"]].append(n)
        elif t == "PullRequestReviewThread":
            c = n.get("comments") or {}
            self.emit("review_threads", {
                "repo": ctx["repo"], "number": ctx.get("number") or 0, "id": nid, "path": n.get("path") or "",
                "line": n.get("line"), "start_line": n.get("startLine"), "original_line": n.get("originalLine"),
                "diff_side": n.get("diffSide") or "", "subject_type": n.get("subjectType") or "",
                "is_resolved": n.get("isResolved") or False, "resolved_by": login(n.get("resolvedBy")),
                "is_outdated": n.get("isOutdated") or False, "is_collapsed": n.get("isCollapsed") or False,
                "comment_ids": [x["id"] for x in c.get("nodes") or [] if x], "data": n})
            if c.get("pageInfo", {}).get("hasNextPage"):
                log(f"review thread {nid} has more than 100 comments; comment_ids is truncated")
        elif t in NOT_EVENTS:
            # PullRequestCommitCommentThread: its comments are commit comments, read from the
            # repository's list so that each has one row, under number 0
            pass
        elif t:
            self.timeline_event(n, ctx)

        if t in REACTABLE and has_reactions(n):
            expand("reactions")
        if t in EDITABLE and n.get("lastEditedAt"):
            expand("userContentEdits")
        return tasks

    def creation(self, n, ctx, type_, time_field="createdAt", **cols):
        """The event of something being written. Its body is the text as first written, which for
        an edited item is the oldest revision - so the event waits for the edit history."""
        actor = n.get("author")
        ev = self.event(n["id"], n.get(time_field) or n.get("createdAt"), type_, ctx, n, actor,
                        body=n.get("body") or "", **cols)
        if n.get("__typename") in EDITABLE and n.get("lastEditedAt"):
            with self.lock:
                self.pending_create[n["id"]] = (ev, n, ctx)
        else:
            self.emit("events", ev)

    def finish_edits(self, subject_id):
        """All revisions of a subject are in: emit an 'edited' event per revision, with the text
        before and after, and the creation event with the original text."""
        with self.lock:
            edits = sorted(self.edits.pop(subject_id, []), key=lambda e: (e["editedAt"], e["createdAt"], e["id"]))
            pending = self.pending_create.pop(subject_id, None)
        if not pending:
            return  # cannot happen: edit history is read exactly when a creation is held back
        ev, n, ctx = pending
        previous = None
        for i, e in enumerate(edits):
            text = e.get("diff")
            # The oldest revision is the text as created when GitHub says so, or when it was made at
            # the creation time: includesCreatedEdit is false on issues whose history plainly
            # starts with the creation (seen on ClickHouse/ClickHouse#136082).
            created = parse_time(n.get("createdAt"))
            if i == 0 and (n.get("includesCreatedEdit") or
                           (created and abs((parse_time(e["editedAt"]) - created).total_seconds()) <= 2)):
                # the first entry is the creation itself
                if text is not None:
                    ev["body"] = text
                previous = text
                continue
            self.emit("events", self.event(e["id"], e["editedAt"], "edited", ctx, n, e.get("editor"),
                                           body=text or "", previous_body=previous or "",
                                           state="revision_deleted" if e.get("deletedAt") else "",
                                           data={k: v for k, v in e.items() if k != "diff"}))
            previous = text if text is not None else previous
        self.emit("events", ev)

    def timeline_event(self, n, ctx):
        t = n["__typename"]
        typ = EVENT_NAMES.get(t) or snake(t[:-5] if t.endswith("Event") else t)
        time_ = n.get("createdAt") or n.get("referencedAt") or (n.get("commit") or {}).get("committedDate")
        actor = n.get("actor") or n.get("author")
        if t == "PullRequestCommit":
            author = (n.get("commit") or {}).get("author") or {}
            actor = author.get("user") or {"login": author.get("name") or ""}
            time_ = (n.get("commit") or {}).get("committedDate")
        commit = n.get("commit") or n.get("afterCommit") or n.get("beforeCommit") or {}
        target = (n.get("assignee") or n.get("requestedReviewer") or n.get("blockedUser")
                  or n.get("enqueuer") or {})
        ref = ""
        for k in ("source", "subject", "canonical", "duplicate", "subIssue", "parent", "blockingIssue",
                  "blockedIssue", "issue", "closer", "discussion"):
            ref = ref_str(n.get(k))
            if ref:
                break
        if t == "ClosedEvent" and n.get("closer"):
            ref = ref_str(n["closer"]) or (n["closer"] or {}).get("oid", "")
        cols = {
            "label": (n.get("label") or {}).get("name", ""),
            "target": login(target) or (target.get("id", "") if target else ""),
            "title": n.get("currentTitle") or n.get("milestoneTitle") or "",
            "previous_title": n.get("previousTitle") or "",
            "commit_id": commit.get("oid", ""),
            "state": n.get("stateReason") or n.get("state") or n.get("previousReviewState") or n.get("lockReason") or "",
            "body": n.get("dismissalMessage") or (n.get("commit") or {}).get("message") or "",
            "ref": ref or n.get("headRefName") or n.get("mergeRefName") or "",
            "data": n,
        }
        if not time_:
            return
        self.emit("events", self.event(n.get("id") or f"{ctx['repo']}#{ctx.get('number')}:{typ}:{time_}:{commit.get('oid', '')}",
                                       time_, typ, ctx, {"__typename": ctx.get("thread_type", ""), "id": ctx.get("thread_id", "")},
                                       actor, **{k: v for k, v in cols.items() if v not in ("", None)}))

    # -- rows for the state tables ------------------------------------------------------------

    def repo_row(self, n):
        return {"id": n["id"], "repo": n.get("nameWithOwner", ""), "description": n.get("description") or "",
                "created_at": n.get("createdAt"), "updated_at": n.get("updatedAt"), "pushed_at": n.get("pushedAt"),
                "is_archived": n.get("isArchived") or False, "is_fork": n.get("isFork") or False,
                "stars": n.get("stargazerCount") or 0,
                "forks": n.get("forkCount") or 0, "watchers": (n.get("watchers") or {}).get("totalCount") or 0,
                "default_branch": (n.get("defaultBranchRef") or {}).get("name", ""),
                "homepage": n.get("homepageUrl") or "", "license": (n.get("licenseInfo") or {}).get("name", ""),
                "primary_language": (n.get("primaryLanguage") or {}).get("name", ""),
                "topics": [x["topic"]["name"] for x in (n.get("repositoryTopics") or {}).get("nodes") or [] if x and x.get("topic")],
                "data": n}

    def issue_row(self, n):
        t = n["__typename"]
        state = n.get("state") or ("CLOSED" if n.get("closed") else "OPEN")
        return {
            "repo": repo_of(n), "number": n["number"], "type": t, "id": n["id"],
            "title": n.get("title") or "", "body": n.get("body") or "", "state": state,
            "state_reason": n.get("stateReason") or "",
            "author": login(n.get("author")), "author_id": actor_id(n.get("author")),
            "author_association": n.get("authorAssociation") or "",
            "created_at": n.get("createdAt"), "updated_at": n.get("updatedAt"), "closed_at": n.get("closedAt"),
            "last_edited_at": n.get("lastEditedAt"),
            "merged_at": n.get("mergedAt"), "merged_by": login(n.get("mergedBy")),
            "is_draft": n.get("isDraft") or False, "locked": n.get("locked") or False,
            "labels": [x["name"] for x in (n.get("labels") or {}).get("nodes") or [] if x],
            "assignees": [x.get("login", "") for x in (n.get("assignees") or {}).get("nodes") or [] if x],
            "milestone": (n.get("milestone") or {}).get("title", ""),
            "comments": n.get("totalCommentsCount") or (n.get("comments") or {}).get("totalCount") or 0,
            "reactions": reactions_map(n),
            "base_ref": n.get("baseRefName") or "", "head_ref": n.get("headRefName") or "",
            "head_repo": (n.get("headRepository") or {}).get("nameWithOwner", ""),
            "head_sha": n.get("headRefOid") or "", "merge_commit": (n.get("mergeCommit") or {}).get("oid", ""),
            "additions": n.get("additions") or 0, "deletions": n.get("deletions") or 0,
            "changed_files": n.get("changedFiles") or 0,
            "category": (n.get("category") or {}).get("name", ""),
            "answer_id": (n.get("answer") or {}).get("id", ""),
            "issue_type": (n.get("issueType") or {}).get("name", ""),
            "parent": ref_str(n.get("parent")),
            "deleted": 0, "data": strip_body(n),
        }

    def comment_row(self, n, ctx, extra):
        t = n["__typename"]
        parent = ""
        if t == "PullRequestReviewComment":
            parent = (n.get("pullRequestReview") or {}).get("id", "")
        elif t == "DiscussionComment":
            parent = (n.get("replyTo") or {}).get("id", "")
        reply_to = (n.get("replyTo") or {}).get("id", "")
        return {
            "repo": ctx["repo"], "number": 0 if t == "CommitComment" else ctx.get("number") or 0, "id": n["id"], "type": t,
            "parent_id": parent, "reply_to": reply_to,
            "author": login(n.get("author")), "author_id": actor_id(n.get("author")),
            "author_association": n.get("authorAssociation") or "",
            "created_at": n.get("createdAt"), "updated_at": n.get("updatedAt"),
            "published_at": n.get("submittedAt") or n.get("publishedAt"), "last_edited_at": n.get("lastEditedAt"),
            "body": n.get("body") or "", "state": n.get("state") or "",
            "path": n.get("path") or "", "line": n.get("line"), "original_line": n.get("originalLine"),
            "start_line": n.get("startLine"), "diff_hunk": n.get("diffHunk") or "",
            "commit_id": (n.get("commit") or {}).get("oid", ""),
            "original_commit_id": (n.get("originalCommit") or {}).get("oid", ""),
            "outdated": n.get("outdated") or False,
            "is_minimized": n.get("isMinimized") or False, "minimized_reason": n.get("minimizedReason") or "",
            "is_answer": n.get("isAnswer") or False, "upvotes": n.get("upvoteCount") or 0,
            "reactions": reactions_map(n), "deleted": 0, "data": strip_body(n),
        }

    def release_row(self, n, ctx):
        return {"repo": ctx["repo"], "id": n["id"], "tag_name": n.get("tagName") or "", "name": n.get("name") or "",
                "description": n.get("description") or "", "author": login(n.get("author")),
                "created_at": n.get("createdAt"), "published_at": n.get("publishedAt"), "updated_at": n.get("updatedAt"),
                "is_draft": n.get("isDraft") or False, "is_prerelease": n.get("isPrerelease") or False,
                "is_latest": n.get("isLatest") or False, "tag_commit": (n.get("tagCommit") or {}).get("oid", ""),
                "reactions": reactions_map(n), "deleted": 0, "data": strip_body(n, "description")}

    # -- running tasks ------------------------------------------------------------------------

    def subject_of(self, task):
        return {"id": task.parent_id, "type": task.parent_type}

    def handle_page(self, task, conn):
        """A page of a connection arrived: visit its nodes, queue the next page and the children."""
        out = []
        ctx = task.ctx
        if conn is None:
            # the parent is gone (deleted, or made private) between listing and reading
            return out, True
        nodes = conn.get("nodes")
        if nodes is None and conn.get("edges") is not None:
            nodes = conn["edges"]
        for n in nodes or []:
            if n is None:
                # a node this token may not read (a fork in an organization with an IP allow
                # list) or one deleted while the page was read: GitHub nulls it in place
                continue
            if task.conn == "stargazers":
                u = n.get("node") or {}
                self.collect_users(u)
                self.emit("events", self.event(f"{task.parent_id}:star:{u.get('id', '')}:{n['starredAt']}", n["starredAt"],
                                               "starred", ctx, {"__typename": "Repository", "id": task.parent_id}, u))
                continue
            if task.conn == "forks":
                self.collect_users(n)
                self.emit("events", self.event(f"{task.parent_id}:fork:{n['id']}", n["createdAt"], "forked", ctx,
                                               {"__typename": "Repository", "id": task.parent_id}, n.get("owner"),
                                               ref=n.get("nameWithOwner", "")))
                continue
            if task.conn in ("labels", "assignees") and task.parent_type in THREAD_TYPES:
                continue  # the first page is in the thread row; a longer list is rare and only logged
            if task.parent_type == "PullRequestReviewThread":
                continue
            out.extend(self.visit_in(n, task))
        done = not conn["pageInfo"]["hasNextPage"]
        if not done:
            out.append(Task(task.parent_id, task.parent_type, task.conn, conn["pageInfo"]["endCursor"], ctx, task.first))
        elif task.conn == "userContentEdits":
            self.finish_edits(task.parent_id)
        return out, done

    def visit_in(self, n, task):
        ctx = task.ctx
        if n and n.get("__typename") in THREAD_TYPES:
            number = n["number"]
            th = Thread(repo_of(n), number, n["__typename"], n["id"], n.get("updatedAt") or "")
            ctx = {"repo": th.repo, "number": number, "thread": th, "thread_type": n["__typename"], "thread_id": n["id"]}
        if n and task.conn == "reactions":
            return self.visit(n, ctx, extra=self.subject_of(task))
        if n and task.conn == "userContentEdits":
            return self.visit(n, ctx, extra={"id": task.parent_id})
        return self.visit(n, ctx, parent=task.parent_type)

    def run(self, tasks):
        """Runs tasks and everything they spawn until nothing is left."""
        queue = collections.deque()
        for t in tasks:
            self._track(t, +1)
            queue.append(t)
        with concurrent.futures.ThreadPoolExecutor(CONCURRENCY) as pool:
            running = set()
            while queue or running:
                while queue and len(running) < CONCURRENCY:
                    batch, weight = [], 0
                    while queue and weight < BATCH_WEIGHT:
                        t = queue[0]
                        w = BATCH_WEIGHT // CONNECTIONS[(t.parent_type, t.conn)][3]
                        if batch and (weight + w > BATCH_WEIGHT or t.solo):
                            break
                        batch.append(queue.popleft())
                        weight += w
                        if t.solo:
                            break
                    running.add(pool.submit(self._run_batch, batch))
                done, running = concurrent.futures.wait(running, return_when=concurrent.futures.FIRST_COMPLETED)
                for f in done:
                    for t in f.result():
                        queue.append(t)
                self.spool.flush()

    def _track(self, task, delta):
        th = task.ctx.get("thread")
        if th is None:
            return
        with self.lock:
            th.pending += delta
            if delta < 0 and th.pending == 0:
                self.thread_done(th)

    def _run_batch(self, batch):
        q = "query { " + " ".join(f"n{i}: node(id: {json.dumps(t.parent_id)}) {{ {t.selection()} }}"
                                   for i, t in enumerate(batch)) + " }"
        t0 = time.time()
        try:
            data, errors = self.gh.graphql(q)
            if time.time() - t0 > 20:
                kinds = collections.Counter(f"{t.parent_type}.{t.conn}" for t in batch)
                log(f"slow request: {time.time() - t0:.0f}s for {dict(kinds)}")
        except RetryLater as e:
            if len(batch) > 1:
                log(f"batch of {len(batch)} failed ({e}); splitting")
                for t in batch:
                    t.solo = True
                return list(batch)  # requeued; _track counts are unchanged, they are still pending
            t = batch[0]
            t.solo = True
            if (t.first or CONNECTIONS[(t.parent_type, t.conn)][2]) > 10:
                t.first = max(5, (t.first or CONNECTIONS[(t.parent_type, t.conn)][2]) // 4)
                log(f"{t.parent_type}.{t.conn} of {t.parent_id} too heavy; retrying with first: {t.first}")
                return [t]
            log(f"giving up on {t.parent_type}.{t.conn} of {t.parent_id}: {e}")
            self._fail(t)
            return []
        bad = collections.defaultdict(list)
        for e in errors:
            path = e.get("path") or []
            key = path[0] if path else None
            bad[key].append(e)
        if None in bad:
            log(f"query-level errors: {json.dumps(bad[None])[:500]}")
        out = []
        for i, t in enumerate(batch):
            alias = f"n{i}"
            node = data.get(alias)
            errs = bad.get(alias) or bad.get(None)
            if node is None and errs:
                if all(e.get("type") == "NOT_FOUND" for e in errs):
                    self._track(t, -1)
                    continue
                log(f"{t.parent_type}.{t.conn} of {t.parent_id}: {json.dumps(errs)[:300]}")
                self._fail(t)
                continue
            if errs:
                # partial data: something below this node could not be read. Keep what came, mark
                # the thread incomplete so nothing is reconciled against a partial picture.
                log(f"partial {t.parent_type}.{t.conn} of {t.parent_id}: {json.dumps(errs)[:300]}")
                self._fail(t, untrack=False)
            new, _ = self.handle_page(t, (node or {}).get("c"))
            for n in new:
                self._track(n, +1)
            out.extend(new)
            self._track(t, -1)
        return out

    def _fail(self, t, untrack=True):
        self.failures += 1
        th = t.ctx.get("thread")
        if th:
            th.failed = True
        if t.conn == "userContentEdits":
            with self.lock:
                self.edits.pop(t.parent_id, None)
                pending = self.pending_create.pop(t.parent_id, None)
            if pending:
                self.emit("events", pending[0])
        if untrack:
            self._track(t, -1)

    def thread_done(self, th):
        if th.failed:
            self.failed_threads.add((th.repo, th.number))
        else:
            self.seen_threads.append((th.id, th.repo, th.number, th.type, th.updated_at, time.time()))
        self.fetched_threads[th.id] = True
        self.emit("threads", {"repo": th.repo, "number": th.number, "type": th.type, "id": th.id,
                              "started_at": th.started, "complete": not th.failed,
                              "comment_ids": sorted(th.comments), "reaction_ids": sorted(th.reactions)})

    def needs_read(self, n):
        """False if this thread was read completely at this updatedAt or later."""
        if n["id"] in self.fetched_threads:
            return False
        with self.state.lock:
            r = self.state.db.execute("SELECT updated_at FROM threads_seen WHERE id = ?", (n["id"],)).fetchone()
        return not r or (n.get("updatedAt") or "") > (r[0] or "")

    def save_progress(self):
        """Users and threads seen, and threads to retry, into state. Called between units of work,
        after the spool is flushed, so that state never claims more than the spool holds."""
        self.spool.flush(force=True)
        self.state.saw_users(self.users)
        self.users = {}
        with self.lock:
            seen, self.seen_threads = self.seen_threads, []
            failed = set(self.failed_threads)
        with self.state.lock:
            self.state.db.execute("BEGIN")
            self.state.db.executemany("INSERT OR REPLACE INTO threads_seen VALUES (?, ?, ?, ?, ?, ?)", seen)
            self.state.db.execute("COMMIT")
        done = {(r, n) for _, r, n, _, _, _ in seen}
        retry = {tuple(x) for x in self.state.get("retry", [])} - done | failed
        self.state.set("retry", sorted(retry))

    def flush_pending(self):
        with self.lock:
            pend = list(self.pending_create.values())
            self.pending_create.clear()
        for ev, _, _ in pend:
            self.emit("events", ev)


def strip_body(n, field="body"):
    """The node without its text: the text has its own column, and keeping it twice doubles the
    largest part of the table."""
    return {k: v for k, v in n.items() if k != field}


################################################################################
# Passes
################################################################################

def list_repos(col):
    repos = []
    cursor = None
    while True:
        q = ('query { organization(login: %s) { c: repositories(first: 20%s, privacy: PUBLIC, '
             'orderBy: {field: NAME, direction: ASC}) { pageInfo { hasNextPage endCursor } nodes { ...F_Repository } } } }'
             % (json.dumps(ORG), f", after: {json.dumps(cursor)}" if cursor else ""))
        data, errors = col.gh.graphql(q)
        if errors:
            log(f"errors listing repositories: {json.dumps(errors)[:300]}")
        org = data["organization"]
        for n in org["c"]["nodes"]:
            if not n:  # a whole repository nulled by a FORBIDDEN field
                continue
            col.collect_users(n)
            col.emit("repos", col.repo_row(n))
            repos.append(n)
        if not org["c"]["pageInfo"]["hasNextPage"]:
            return repos
        cursor = org["c"]["pageInfo"]["endCursor"]


def listing(col, repo, conn, since, ctx):
    """Pages through a repository's issues/PRs/discussions newest-updated first, down to `since`
    (an ISO time) or to the end, running each page's threads to completion before the next page."""
    state_key = f"cursor:{repo['nameWithOwner']}:{conn}:{since or 'full'}"
    cursor = col.state.get(state_key)
    pages = 0
    first = None  # the connection's page size, halved while a page keeps timing out
    while True:
        t = Task(repo["id"], "Repository", conn, cursor, ctx, first)
        try:
            data, errors = col.gh.graphql(f"query {{ n0: node(id: {json.dumps(repo['id'])}) {{ {t.selection()} }} }}")
        except RetryLater as e:
            size = first or CONNECTIONS[("Repository", conn)][2]
            if size <= 1:
                log(f"{repo['nameWithOwner']} {conn}: {e}; left for the next pass")
                col.listing_failures += 1
                return
            first = max(1, size // 2)
            log(f"{repo['nameWithOwner']} {conn}: {e}; retrying with pages of {first}")
            continue
        if errors:
            log(f"{repo['nameWithOwner']} {conn}: {json.dumps(errors)[:300]}")
            if not data.get("n0"):
                col.listing_failures += 1
                return
        c = data["n0"]["c"]
        page = [n for n in c["nodes"] or [] if n is not None]
        fresh = [n for n in page if not since or (n.get("updatedAt") or "") >= since]
        tasks = []
        for n in fresh:
            if col.needs_read(n):
                tasks.extend(col.visit_in(n, t))
        # threads with no tasks at all are complete now
        col.run(tasks)
        col.save_progress()
        pages += 1
        if len(fresh) < len(page) or not c["pageInfo"]["hasNextPage"]:
            col.state.delete(state_key)
            log(f"{repo['nameWithOwner']} {conn}: done, {pages} pages, total {c['totalCount']}")
            return
        cursor = c["pageInfo"]["endCursor"]
        col.state.set(state_key, cursor)
        if pages % 20 == 0:
            log(f"{repo['nameWithOwner']} {conn}: {pages} pages; cost so far {col.gh.cost}, "
                f"{col.gh.remaining} left; rows {dict(col.spool.counts)}")


def small_lists(col, repo, since):
    """Releases, labels, milestones, commit comments, stars, forks: read whole (stars and forks
    down to `since`), since they are small or ordered."""
    ctx = {"repo": repo["nameWithOwner"], "number": 0}
    # Read whole once a day: they have no updatedAt ordering to stop on, and a webhook-less edit
    # of an old release would otherwise never be seen. Small: a few pages for the largest repository.
    key = f"small_lists_at:{repo['nameWithOwner']}"
    if not since or col.state.get(key, 0) < time.time() - 86400:
        col.run([Task(repo["id"], "Repository", c, None, ctx)
                 for c in ("releases", "labels", "milestones", "commitComments")])
        col.state.set(key, time.time())
    for conn, field in (("stargazers", "starredAt"), ("forks", "createdAt")):
        if col.state.get(f"forbidden:{conn}", 0):
            continue
        cursor = None
        while True:
            t = Task(repo["id"], "Repository", conn, cursor, ctx)
            data, errors = col.gh.graphql(f"query {{ n0: node(id: {json.dumps(repo['id'])}) {{ {t.selection()} }} }}")
            c = (data.get("n0") or {}).get("c")
            if not c:
                # An App installation token may not list stargazers at all (FORBIDDEN): the
                # `star` webhook records them instead, so say it once and stop asking.
                if any(e.get("type") == "FORBIDDEN" for e in errors or []):
                    if not col.state.get(f"forbidden:{conn}", 0):
                        log(f"{conn}: FORBIDDEN to this token, skipped from now on (webhooks record them)")
                    col.state.set(f"forbidden:{conn}", 1)
                else:
                    log(f"{repo['nameWithOwner']} {conn}: {json.dumps(errors)[:300]}")
                break
            items = c.get("edges") if conn == "stargazers" else c.get("nodes")
            items = [x for x in items or [] if x is not None]
            fresh = [x for x in items if not since or (x.get(field) or "") >= since]
            c2 = dict(c)
            if conn == "stargazers":
                c2["edges"] = fresh
            else:
                c2["nodes"] = fresh
            c2["pageInfo"] = {"hasNextPage": False}
            col.handle_page(t, c2)
            if len(fresh) < len(items or []) or not c["pageInfo"]["hasNextPage"]:
                break
            cursor = c["pageInfo"]["endCursor"]
    col.spool.flush(force=True)


THREAD_SELECTION = "...F_Issue ...F_PullRequest ...F_Discussion"


def read_threads(col, nodes, why):
    """Reads each given issue/PR/discussion node and everything under it."""
    parent = Task(None, "Repository", "issues", None, {"repo": "", "number": 0})
    tasks = []
    for n in nodes:
        if n and n.get("__typename") in THREAD_TYPES and n["id"] not in col.fetched_threads:
            tasks.extend(col.visit_in(n, parent))
    col.run(tasks)
    col.spool.flush(force=True)
    if nodes:
        log(f"{why}: read {len(nodes)} threads; cost so far {col.gh.cost}, {col.gh.remaining} left")


def by_number(col, pairs, why):
    """Threads named by (repo, number): from webhooks, or read incompletely last time. Refetched
    whatever their updatedAt says, since some changes (a deleted comment) do not move it."""
    want = collections.defaultdict(set)
    for repo, number in pairs:
        if "/" in repo and int(number) > 0:
            want[repo].add(int(number))
    for name, numbers in want.items():
        numbers = sorted(numbers)
        owner, short = name.split("/", 1)
        for i in range(0, len(numbers), 20):
            chunk = numbers[i:i + 20]
            # a number is an issue, a pull request or a discussion; the wrong two answer NOT_FOUND
            q = "query { r: repository(owner: %s, name: %s) { %s } }" % (
                json.dumps(owner), json.dumps(short),
                " ".join(f"i{n}: issueOrPullRequest(number: {n}) {{ ...F_Issue ...F_PullRequest }} "
                         f"d{n}: discussion(number: {n}) {{ ...F_Discussion }}" for n in chunk))
            data, _ = col.gh.graphql(q)
            read_threads(col, [n for n in (data.get("r") or {}).values() if n], f"{name} {why}")


def search(col, kind, since):
    """Every issue and pull request (kind ISSUE) or discussion (DISCUSSION) of the organization
    updated since `since`, oldest change first. Search stops at 1,000 results, so on reaching that
    it starts again from the last updatedAt it saw."""
    total = 0
    while True:
        query = f"org:{ORG} is:public updated:>={since} sort:updated-asc"
        cursor, seen, last = None, 0, since
        while True:
            q = "query { s: search(type: %s, query: %s, first: 50%s) { issueCount discussionCount %s nodes { %s } } }" % (
                kind, json.dumps(query), f", after: {json.dumps(cursor)}" if cursor else "", PAGE, THREAD_SELECTION)
            data, errors = col.gh.graphql(q)
            s = data.get("s")
            if not s:
                log(f"search {query!r}: {json.dumps(errors)[:300]}")
                col.listing_failures += 1
                return total
            nodes = [n for n in s["nodes"] if n and n.get("id")]
            seen += len(nodes)
            todo = [n for n in nodes if col.needs_read(n)]
            read_threads(col, todo, f"search {kind}")
            total += len(todo)
            if nodes:
                last = max(last, nodes[-1].get("updatedAt") or last)
            if not s["pageInfo"]["hasNextPage"]:
                break
            cursor = s["pageInfo"]["endCursor"]
        count = s.get("issueCount") or s.get("discussionCount") or 0
        if seen >= 1000 and count > seen and last > since:
            since = last
            continue
        return total


def reread(col):
    """Threads active in the last CHG_REREAD_DAYS (default 30), read again once a day. Reactions
    send no webhook and do not move updatedAt, so this is the only way they are seen; it also
    catches anything the search index missed."""
    days = float(os.environ.get("CHG_REREAD_DAYS", "30"))
    limit = int(os.environ.get("CHG_REREAD_PER_PASS", "300"))
    cutoff = (datetime.datetime.now(datetime.timezone.utc) - datetime.timedelta(days=days)).strftime("%Y-%m-%dT%H:%M:%SZ")
    with col.state.lock:
        ids = [r[0] for r in col.state.db.execute(
            "SELECT id FROM threads_seen WHERE updated_at >= ? AND read_at < ? ORDER BY read_at LIMIT ?",
            (cutoff, time.time() - 86400, limit))]
    for i in range(0, len(ids), 20):
        data, _ = col.gh.graphql("query { nodes(ids: %s) { __typename %s } }" % (json.dumps(ids[i:i + 20]), THREAD_SELECTION))
        read_threads(col, [n for n in data.get("nodes") or [] if n], "re-read")


def repositories(col, refresh):
    """The organization's public repositories, read at most hourly; between reads, from state."""
    cached = col.state.get("repos")
    if refresh or not cached or col.state.get("repos_at", 0) < time.time() - 3600:
        repos = list_repos(col)
        cached = [{"id": r["id"], "nameWithOwner": r["nameWithOwner"], "name": r["name"],
                   "hasDiscussionsEnabled": r.get("hasDiscussionsEnabled")} for r in repos]
        col.state.set("repos", cached)
        col.state.set("repos_at", time.time())
        log(f"{len(cached)} public repositories in {ORG}")
    return cached


def iso(t):
    return t.strftime("%Y-%m-%dT%H:%M:%SZ")


def crawl(args):
    gh, spool, state = GitHub(), Spool(SPOOL), State(STATE)
    col = Collector(gh, spool, state)
    start = now_iso()
    start_dt = datetime.datetime.now(datetime.timezone.utc)
    only = set(args.repos.split(",")) if args.repos else None
    repos = [r for r in repositories(col, args.full)
             if not only or r["nameWithOwner"] in only or r["name"] in only]

    if args.full:
        # The backfill. Each repository's lists are paged with a cursor kept in state, so a
        # restart continues where it stopped; a finished repository is skipped. The incremental
        # passes start from the moment the first backfill started, so whatever changed while it
        # ran is read again by them.
        if state.get("search_watermark") is None:
            state.set("search_watermark", iso(start_dt))
        for r in repos:
            name = r["nameWithOwner"]
            if state.get(f"backfilled:{name}") and not args.again:
                continue
            failures = col.listing_failures
            ctx = {"repo": name, "number": 0}
            for conn in ["issues", "pullRequests"] + (["discussions"] if r.get("hasDiscussionsEnabled") else []):
                listing(col, r, conn, None, ctx)
            small_lists(col, r, None)
            col.flush_pending()
            if col.listing_failures == failures:
                state.set(f"backfilled:{name}", start)
            col.save_progress()
            log(f"{name}: backfilled; cost {gh.cost}, {gh.remaining} left, rows {dict(spool.counts)}")
    else:
        # 1. threads named by webhooks since the last pass, and those read incompletely last time
        dirty = os.environ.get("CHG_DIRTY")
        pairs = [tuple(x) for x in state.get("retry", [])]
        if dirty and os.path.exists(dirty):
            pairs += [tuple(line.rstrip("\n").split("\t")[:2]) for line in open(dirty) if "\t" in line]
        by_number(col, pairs, "named by webhooks or retried")
        col.save_progress()
        # 2. everything updated since the last complete pass, organization-wide
        mark = state.get("search_watermark")
        since = iso(parse_time(mark) - datetime.timedelta(minutes=30)) if mark else iso(start_dt - datetime.timedelta(days=1))
        failures = col.listing_failures
        n = search(col, "ISSUE", since)
        if any(r.get("hasDiscussionsEnabled") for r in repos):
            n += search(col, "DISCUSSION", since)
        log(f"search since {since}: {n} threads changed")
        col.save_progress()
        # 3. recently active threads again, for reactions
        reread(col)
        col.save_progress()
        # 4. per repository, daily: releases, labels, milestones, commit comments, stars, forks;
        #    weekly: a listing of what changed in the last eight days, in case search missed it
        week = iso(start_dt - datetime.timedelta(days=8))
        for r in repos:
            name = r["nameWithOwner"]
            if state.get(f"small_lists_at:{name}", 0) < time.time() - 86400:
                small_lists(col, r, iso(start_dt - datetime.timedelta(days=2)))
            if state.get(f"backstop_at:{name}", 0) < time.time() - 7 * 86400:
                for conn in ["issues", "pullRequests"] + (["discussions"] if r.get("hasDiscussionsEnabled") else []):
                    listing(col, r, conn, week, {"repo": name, "number": 0})
                state.set(f"backstop_at:{name}", time.time())
            col.save_progress()
        col.flush_pending()
        if col.listing_failures == failures:
            state.set("search_watermark", iso(start_dt))
        else:
            log(f"{col.listing_failures - failures} searches or listings failed; watermark stays at {mark}")
    col.flush_pending()
    col.save_progress()
    spool.flush(force=True)
    stats(col, "backfill" if args.full else "crawl", start)
    log(f"done: cost {gh.cost}, {gh.requests} requests, {col.failures} failures, rows {dict(spool.counts)}")
    return 0


def users(args):
    gh, spool, state = GitHub(), Spool(SPOOL), State(STATE)
    col = Collector(gh, spool, state)
    start = now_iso()
    ttl = float(os.environ.get("CHG_USER_TTL_DAYS", "7")) * 86400
    with state.lock:
        rows = state.db.execute("SELECT id FROM users WHERE gone = 0 AND fetched_at < ? ORDER BY fetched_at LIMIT ?",
                                (time.time() - ttl, int(os.environ.get("CHG_USERS_PER_RUN", "20000")))).fetchall()
    ids = [r[0] for r in rows]
    log(f"{len(ids)} profiles to read")
    fetched = skipped = 0
    queue = [ids[i:i + 50] for i in range(0, len(ids), 50)]
    while queue:
        chunk = queue.pop(0)
        try:
            data, errors = gh.graphql("query { nodes(ids: %s) { __typename ... on Node { id } "
                                      "...F_User ...F_Bot ...F_Organization ...F_Mannequin } }" % json.dumps(chunk))
        except RetryLater as e:
            # a batch GitHub keeps answering with 502: split it; a single account that still
            # fails keeps its old fetched_at, so the next run asks for it again
            if len(chunk) > 1:
                half = len(chunk) // 2
                queue[:0] = [chunk[:half], chunk[half:]]
            else:
                log(f"profiles: skipping {chunk[0]}: {e}")
                skipped += 1
            continue
        if errors and not data.get("nodes"):
            # the whole batch failed (a field the credentials may not read): stop rather than
            # mark fifty accounts as gone
            log(f"profiles: {json.dumps(errors)[:400]}")
            col.failures += 1
            break
        if errors:
            log(f"profiles, partly: {json.dumps(errors)[:300]}")
        got = {}
        for n in data.get("nodes") or []:
            if n and n.get("id"):
                got[n["id"]] = n
                col.emit("users", user_row(n))
        gone = [x for x in chunk if x not in got]
        with state.lock:
            state.db.execute("BEGIN")
            state.db.executemany("UPDATE users SET fetched_at = ? WHERE id = ?", [(time.time(), x) for x in got])
            # a node that no longer resolves is a deleted account; ask again in a month, not daily
            state.db.executemany("UPDATE users SET fetched_at = ? WHERE id = ?",
                                 [(time.time() + 23 * 86400, x) for x in gone])
            state.db.execute("COMMIT")
        fetched += len(got)
        spool.flush()
    spool.flush(force=True)
    log(f"read {fetched} profiles, skipped {skipped}; cost {gh.cost}")
    stats(col, "users", start)
    return 0


def user_row(n):
    t = n["__typename"]
    return {"id": n["id"], "login": n.get("login") or "", "type": t, "name": n.get("name") or "",
            "company": n.get("company") or "", "location": n.get("location") or "", "bio": n.get("bio") or n.get("description") or "",
            "email": n.get("email") or "", "website": n.get("websiteUrl") or "", "twitter": n.get("twitterUsername") or "",
            "avatar_url": n.get("avatarUrl") or "", "created_at": n.get("createdAt"), "updated_at": n.get("updatedAt"),
            "followers": (n.get("followers") or {}).get("totalCount") or 0,
            "following": (n.get("following") or {}).get("totalCount") or 0,
            "public_repos": (n.get("repositories") or {}).get("totalCount") or 0,
            "data": n, "observed_at": now_iso()}


def stats(col, kind, start):
    col.spool.write("crawls", {"started_at": start, "finished_at": now_iso(), "kind": kind, "pid": os.getpid(),
                               "requests": col.gh.requests, "cost": col.gh.cost, "failures": col.failures,
                               "rate_remaining": col.gh.remaining or 0, "credential": col.gh.token.kind,
                               "rows": dict(col.spool.counts)})
    col.spool.flush(force=True)


################################################################################
# Webhooks
################################################################################

# (event, action) pairs whose content the crawler reads anyway, with ids, from the API; for these
# the delivery stays in clickhouse_github_webhooks but adds no event, so a label is not added
# twice. Everything else - deletions above all, which the API cannot show - becomes an event.
COVERED = {
    "issues": {"opened", "edited", "closed", "reopened", "labeled", "unlabeled", "assigned", "unassigned",
               "milestoned", "demilestoned", "locked", "unlocked", "pinned", "unpinned", "typed", "untyped"},
    "issue_comment": {"created", "edited"},
    "pull_request": {"opened", "edited", "closed", "reopened", "labeled", "unlabeled", "assigned", "unassigned",
                     "milestoned", "demilestoned", "locked", "unlocked", "review_requested",
                     "review_request_removed", "ready_for_review", "converted_to_draft", "synchronize",
                     "auto_merge_enabled", "auto_merge_disabled", "enqueued", "dequeued"},
    "pull_request_review": {"submitted", "edited", "dismissed"},
    "pull_request_review_comment": {"created", "edited"},
    "discussion": {"created", "edited", "answered", "closed"},
    "discussion_comment": {"created", "edited"},
    "commit_comment": {"created"},
    "release": {"published", "created", "released", "prereleased", "edited"},
    "star": {"created"},
    "fork": {""},
    "sub_issues": {"sub_issue_added", "sub_issue_removed", "parent_issue_added", "parent_issue_removed"},
    "issue_dependencies": {"blocked_by_added", "blocked_by_removed", "blocking_added", "blocking_removed"},
}


def webhook_subject(p):
    for k in ("comment", "review", "thread", "discussion", "pull_request", "issue", "release", "label",
              "milestone", "workflow_run", "workflow_job", "check_run", "check_suite", "deployment"):
        if isinstance(p.get(k), dict):
            return k, p[k]
    return "", {}


def webhooks(args):
    """Reads deliveries (JSONEachRow of clickhouse_github_webhooks) on stdin; writes event rows
    to the spool and the threads they touched to CHG_DIRTY."""
    spool = Spool(SPOOL)
    dirty = set()
    n = 0
    for line in sys.stdin:
        d = json.loads(line)
        p = d["payload"] if isinstance(d["payload"], dict) else json.loads(d["payload"])
        repo = (p.get("repository") or {}).get("full_name", "")
        number = ((p.get("issue") or p.get("pull_request") or p.get("discussion") or {}).get("number") or 0)
        if repo and number:
            dirty.add((repo, number))
        if d.get("action", "") in COVERED.get(d["event"], ()):
            continue
        kind, subj = webhook_subject(p)
        changes = p.get("changes") or {}
        row = {"event_id": d["delivery_id"], "time": d["received_at"], "type": f"{d['event']}.{d['action']}".rstrip("."),
               "source": "webhook", "repo": repo, "number": number,
               "subject_type": kind, "subject_id": subj.get("node_id", ""),
               "actor": (p.get("sender") or {}).get("login", ""), "actor_id": (p.get("sender") or {}).get("node_id", ""),
               "label": (p.get("label") or {}).get("name", ""),
               "title": subj.get("title") or subj.get("name") or "",
               "previous_title": (changes.get("title") or {}).get("from", ""),
               "body": subj.get("body") or "", "previous_body": (changes.get("body") or {}).get("from", ""),
               "commit_id": p.get("after") or subj.get("head_sha") or subj.get("commit_id") or "",
               "state": subj.get("conclusion") or subj.get("state") or subj.get("status") or "",
               "ref": p.get("ref") or "", "data": {k: v for k, v in p.items() if k not in ("repository", "sender", "organization", "installation")},
               "observed_at": d["received_at"]}
        spool.write("events", row)
        n += 1
    spool.flush(force=True)
    out = os.environ.get("CHG_DIRTY")
    if out:
        with open(out + ".tmp", "w") as f:
            for r, num in sorted(dirty):
                f.write(f"{r}\t{num}\n")
        os.rename(out + ".tmp", out)
    log(f"{n} webhook events, {len(dirty)} threads to refetch")
    return 0


def main():
    import argparse
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="cmd", required=True)
    c = sub.add_parser("crawl")
    c.add_argument("--repos")
    c.add_argument("--full", action="store_true", help="backfill: every thread of every repository")
    c.add_argument("--again", action="store_true", help="with --full: also repositories already backfilled")
    sub.add_parser("users")
    sub.add_parser("webhooks")
    args = ap.parse_args()
    sys.exit({"crawl": crawl, "users": users, "webhooks": webhooks}[args.cmd](args))


if __name__ == "__main__":
    main()
