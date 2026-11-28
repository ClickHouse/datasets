#!/usr/bin/env python3
"""Read KEXP's public API (https://api.kexp.org/v2/) into JSONEachRow files.

    fetch.py plays <first day> <day after the last> <out.ndjson>   every play in [first, last), UTC
    fetch.py list <endpoint> <out.ndjson>                          all of shows/hosts/programs/timeslots
    fetch.py play <id>                                             one play as a JSON line, or "404"

Each command prints a one-line JSON summary on stdout ({"rows": ..., "requests": ...}) that the
loader writes to the ledger. Exit status 3 means the API would not answer after the retries - the
caller treats that as a block and stops the whole run rather than moving on to the next month - and
exit status 4 means a record arrived in a shape this file does not know, which is a change for a
person to look at, not something to load around.

Why plays are read one day at a time

The plays endpoint pages by offset and returns no `count`. Two things follow from that.

First, offset paging is not something to trust over a long list. The unfiltered list stops
answering at offset 2,649,775 - from either end: `ordering=airdate` runs out on 2020-01-07 and
`ordering=-airdate` on 2008-07-12, so no single listing reaches every play, and the figure is a cap,
not a count. Within a filtered window paging works, but the sort is on `airdate` alone and nothing
makes ties come back in the same order on two requests, so a page boundary that falls inside a tie
can return one play twice and another never.

Second, without a count there is nothing to check a paged window against.

So the unit of request is a window small enough to come back in one page: a UTC day, which in
2015 was about 420 plays against a page of 1,000. A day that fills the page is cut in half and
each half asked again, down to one second; only a single second holding a thousand plays would
fall back to offset paging, and no second does. A page that is not full is, by construction, the
whole window - which is the count the API will not give.

`airdate_after` and `airdate_before` are both inclusive (checked 2026-11-28 on play 3738013: a
window from its airdate to its airdate returns it). A play exactly on a boundary therefore comes
back twice, once from each side; every window keeps only [start, end) by its own reading of the
airdate, so each play is counted in exactly one day and one month.
"""
import datetime as dt
import json
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

BASE = os.environ.get("KEXP_API", "https://api.kexp.org/v2")
UA = os.environ.get("KEXP_UA", "ClickHouse-datasets/1.0")
PAGE = 1000          # the most the API returns per request; asking for more gets 1,000
ATTEMPTS = 7         # 1+2+4+...+64 s of backoff: two minutes before declaring a block

# Every key a play has carried in the sample checked on 2026-11-28 (2001, 2008, 2015, 2020, 2026).
# An airbreak carries the first eleven only; a trackplay all of them.
PLAY_KEYS = {
    "id", "uri", "airdate", "show", "show_uri", "image_uri", "thumbnail_uri", "comment",
    "location", "location_name", "play_type",
    "song", "track_id", "recording_id", "artist", "artist_ids", "album", "release_id",
    "release_group_id", "labels", "label_ids", "release_date", "rotation_status", "is_local",
    "is_request", "is_live",
}
LIST_KEYS = {
    "shows": {"id", "uri", "program", "program_uri", "hosts", "host_uris", "program_name",
              "program_tags", "host_names", "tagline", "image_uri", "program_image_uri",
              "start_time", "location", "location_name"},
    "hosts": {"id", "uri", "name", "image_uri", "thumbnail_uri", "is_active", "location"},
    "programs": {"id", "uri", "name", "description", "tags", "image_uri", "thumbnail_uri",
                 "is_active", "location", "location_name"},
    "timeslots": {"id", "uri", "program", "program_uri", "program_name", "program_tags", "hosts",
                  "host_uris", "host_names", "weekday", "start_date", "end_date", "start_time",
                  "end_time", "duration"},
}

requests = 0


class Blocked(Exception):
    pass


def get(path, params=None, allow_404=False):
    """One API request, retried with backoff on anything that might pass."""
    global requests
    url = BASE + "/" + path + ("?" + urllib.parse.urlencode(params) if params else "")
    last = None
    for i in range(ATTEMPTS):
        requests += 1
        try:
            req = urllib.request.Request(url, headers={"User-Agent": UA, "Accept": "application/json"})
            with urllib.request.urlopen(req, timeout=180) as r:
                return json.load(r)
        except urllib.error.HTTPError as e:
            if e.code == 404 and allow_404:
                return None
            last = "HTTP %d" % e.code
            # A 4xx other than 429 is not going to change on a retry; asking five more times at
            # the moment the server said no is exactly what not to do.
            if 400 <= e.code < 500 and e.code != 429:
                break
            retry_after = e.headers.get("Retry-After") if e.headers else None
            if retry_after and retry_after.isdigit():
                time.sleep(min(int(retry_after), 300))
                continue
        except Exception as e:  # noqa: BLE001 - network, DNS, timeout, a truncated body
            last = repr(e)
        time.sleep(2 ** i)
    raise Blocked("%s: %s" % (url, last))


def parse_airdate(s):
    # "2000-12-31T17:15:17-08:00" and "2020-01-08T04:02:50.407000-08:00"; always with an offset.
    t = dt.datetime.fromisoformat(s)
    if t.tzinfo is None:
        raise ValueError("airdate without an offset: %r" % s)
    return t


def iso(t):
    return t.astimezone(dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%S.%fZ")


def window(start, end, out, seen):
    """Every play with start <= airdate < end, appended to `out`. Returns how many were new."""
    d = get("plays/", {"limit": PAGE, "ordering": "airdate",
                       "airdate_after": iso(start), "airdate_before": iso(end)})
    results = d["results"]
    if len(results) >= PAGE:
        if end - start > dt.timedelta(seconds=1):
            mid = start + (end - start) / 2
            return window(start, mid, out, seen) + window(mid, end, out, seen)
        results = paged(start, end)
    n = 0
    for r in results:
        extra = set(r) - PLAY_KEYS
        if extra:
            print("play %s has fields this loader does not know: %s" % (r.get("id"), sorted(extra)),
                  file=sys.stderr)
            sys.exit(4)
        a = parse_airdate(r["airdate"])
        if not (start <= a < end) or r["id"] in seen:
            continue
        seen.add(r["id"])
        out.write(json.dumps(r, ensure_ascii=False, separators=(",", ":")) + "\n")
        n += 1
    return n


def paged(start, end):
    """The fallback for a single second holding a full page: offset paging. Never seen to fire."""
    print("a full page within one second at %s; paging by offset" % iso(start), file=sys.stderr)
    rows, offset = [], 0
    while True:
        d = get("plays/", {"limit": PAGE, "offset": offset, "ordering": "airdate",
                           "airdate_after": iso(start), "airdate_before": iso(end)})
        rows += d["results"]
        if len(d["results"]) < PAGE:
            return rows
        offset += PAGE


def cmd_plays(first, last, path):
    start = dt.datetime.fromisoformat(first).replace(tzinfo=dt.timezone.utc)
    stop = dt.datetime.fromisoformat(last).replace(tzinfo=dt.timezone.utc)
    seen, rows = set(), 0
    with open(path + ".tmp", "w", encoding="utf-8") as out:
        day = start
        while day < stop:
            nxt = min(day + dt.timedelta(days=1), stop)
            rows += window(day, nxt, out, seen)
            day = nxt
    os.replace(path + ".tmp", path)
    print(json.dumps({"rows": rows, "requests": requests}))


def cmd_list(endpoint, path):
    """A whole small endpoint. Pages by offset, newest first (the API ignores `ordering` here).

    The list can move while it is read - shows takes about ten minutes, and a show that starts in
    that time is inserted at the head and pushes everything after it one place down the pages. That
    repeats a row rather than losing one, and the repeat is dropped by id. The API's `count` on the
    first page is then the floor of what must have arrived."""
    keys = LIST_KEYS[endpoint]
    seen, offset, count = set(), 0, None
    with open(path + ".tmp", "w", encoding="utf-8") as out:
        while True:
            d = get(endpoint + "/", {"limit": PAGE, "offset": offset})
            if count is None:
                count = d.get("count")
            for r in d["results"]:
                extra = set(r) - keys
                if extra:
                    print("%s %s has fields this loader does not know: %s"
                          % (endpoint, r.get("id"), sorted(extra)), file=sys.stderr)
                    sys.exit(4)
                if r["id"] in seen:
                    continue
                seen.add(r["id"])
                out.write(json.dumps(r, ensure_ascii=False, separators=(",", ":")) + "\n")
            if len(d["results"]) < PAGE:
                break
            offset += PAGE
    os.replace(path + ".tmp", path)
    print(json.dumps({"rows": len(seen), "requests": requests, "count": count}))


def cmd_play(play_id):
    r = get("plays/%d/" % int(play_id), allow_404=True)
    if r is None:
        print("404")
        return
    extra = set(r) - PLAY_KEYS
    if extra:
        print("play %s has fields this loader does not know: %s" % (play_id, sorted(extra)),
              file=sys.stderr)
        sys.exit(4)
    print(json.dumps(r, ensure_ascii=False, separators=(",", ":")))


def main():
    try:
        if sys.argv[1] == "plays":
            cmd_plays(sys.argv[2], sys.argv[3], sys.argv[4])
        elif sys.argv[1] == "list":
            cmd_list(sys.argv[2], sys.argv[3])
        elif sys.argv[1] == "play":
            cmd_play(sys.argv[2])
        else:
            sys.exit("unknown command %s" % sys.argv[1])
    except Blocked as e:
        print("the API is not answering: %s" % e, file=sys.stderr)
        sys.exit(3)


if __name__ == "__main__":
    main()
