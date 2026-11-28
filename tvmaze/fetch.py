#!/usr/bin/env python3
"""Fetches TVmaze shows, two requests each, and writes one JSONEachRow line per show.

    fetch.py <ids file> <out file>

For every line "<id>\t<updated>" of <ids file> (updated being the update index's timestamp):

  /shows/<id>?embed[]=cast&embed[]=crew&embed[]=akas&embed[]=seasons
  /shows/<id>/episodes?specials=1

The second request exists because embed[]=episodes leaves specials out, and specials are not a
rounding error: 101 of Doctor Who's 254 episodes are specials. There is no embed that includes
them, so the episode list is its own request.

Each output line is {"id", "updated", "fetched_at", "deleted", "show", "episodes"}, where show
and episodes are the response bodies as served (show without episodes, episodes as an array). A
404, or a redirect to a different show (a merge), is written as a tombstone: deleted = 1, empty
bodies, which hides the show from `tvmaze_show_json FINAL`. The tombstone carries the index's
timestamp, so that the loader treats the show as settled until the index says it changed again.

The rate is TVMAZE_RPS requests a second (default 2), the speed TVmaze's documentation promises
not to refuse: "at least 20 calls every 10 seconds per IP address". A 429 is retried after a
pause, as the documentation asks, with the pause doubling each time; a show whose requests keep
failing is left out of the output (and so stays pending for the next run). Exit codes:

  0   every id was written
  3   some ids failed and were left out (the caller decides how many is too many)
  75  the source is refusing us: TVMAZE_MAX_CONSECUTIVE_FAILURES shows in a row failed. The
      caller must stop rather than walk the rest of its queue into the same wall.

The output is written to <out file>.tmp and renamed at the end, so a file that exists is complete.
"""

import json
import os
import sys
import time
import urllib.error
import urllib.request

BASE = os.environ.get("TVMAZE_API", "https://api.tvmaze.com")
RPS = float(os.environ.get("TVMAZE_RPS", "2"))
MAX_CONSECUTIVE = int(os.environ.get("TVMAZE_MAX_CONSECUTIVE_FAILURES", "20"))
UA = "ClickHouse-datasets/1.0 (+https://github.com/ClickHouse/datasets)"

_last = [0.0]


class Gone(Exception):
    """The show does not exist (any more) under this id."""


def get(path):
    """GET a path, paced to RPS, retrying 429/5xx/network errors. Returns the parsed JSON."""
    delay = 5.0
    for attempt in range(6):
        wait = _last[0] + 1.0 / RPS - time.monotonic()
        if wait > 0:
            time.sleep(wait)
        _last[0] = time.monotonic()
        req = urllib.request.Request(BASE + path, headers={"User-Agent": UA, "Accept": "application/json"})
        try:
            with urllib.request.urlopen(req, timeout=60) as r:
                return json.loads(r.read()), r.geturl()
        except urllib.error.HTTPError as e:
            if e.code == 404:
                raise Gone()
            if e.code != 429 and e.code < 500:
                raise
            retry_after = e.headers.get("Retry-After")
            pause = float(retry_after) if retry_after and retry_after.isdigit() else delay
            print(f"tvmaze: HTTP {e.code} on {path}, retrying in {pause:.0f} s", file=sys.stderr)
        except (urllib.error.URLError, TimeoutError, ConnectionError, json.JSONDecodeError) as e:
            pause = delay
            print(f"tvmaze: {e!r} on {path}, retrying in {pause:.0f} s", file=sys.stderr)
        time.sleep(pause)
        delay = min(delay * 2, 120)
    raise RuntimeError(f"giving up on {path}")


def fetch_show(sid, index_updated):
    now = time.strftime("%Y-%m-%d %H:%M:%S", time.gmtime())
    tomb = {"id": sid, "updated": index_updated, "fetched_at": now, "deleted": 1, "show": "", "episodes": ""}
    try:
        show, final_url = get(f"/shows/{sid}?embed[]=cast&embed[]=crew&embed[]=akas&embed[]=seasons")
        if show.get("id") != sid:
            # Merged into another show: the survivor is in the index under its own id.
            return tomb
        episodes, _ = get(f"/shows/{sid}/episodes?specials=1")
    except Gone:
        return tomb
    if not isinstance(episodes, list):
        raise RuntimeError(f"episodes of {sid} is not a list")
    return {
        "id": sid,
        "updated": int(show.get("updated") or 0),
        "fetched_at": now,
        "deleted": 0,
        "show": json.dumps(show, ensure_ascii=False, separators=(",", ":")),
        "episodes": json.dumps(episodes, ensure_ascii=False, separators=(",", ":")),
    }


def main():
    ids_file, out_file = sys.argv[1], sys.argv[2]
    ids = [tuple(int(v) for v in line.split("\t")) for line in open(ids_file) if line.strip()]
    failed = consecutive = 0
    blocked = False
    with open(out_file + ".tmp", "w", encoding="utf-8") as out:
        for sid, index_updated in ids:
            try:
                row = fetch_show(sid, index_updated)
            except Exception as e:  # noqa: BLE001 - every failure is counted and reported
                failed += 1
                consecutive += 1
                print(f"tvmaze: show {sid} failed: {e!r}", file=sys.stderr)
                if consecutive >= MAX_CONSECUTIVE:
                    print(f"tvmaze: {consecutive} shows in a row failed; the source is refusing us",
                          file=sys.stderr)
                    blocked = True
                    break
                continue
            consecutive = 0
            out.write(json.dumps(row, ensure_ascii=False) + "\n")
    # What was fetched before a block is still good, and is worth keeping: the caller loads it
    # and then stops.
    os.replace(out_file + ".tmp", out_file)
    sys.exit(75 if blocked else 3 if failed else 0)


if __name__ == "__main__":
    main()
