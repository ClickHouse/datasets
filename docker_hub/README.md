# Docker Hub, live — every push as it happens, the tags and layers it made, and the repositories behind them

Our own collection from Docker Hub, running since December 2026. A collector watches Docker Hub's
search sorted by update time, about once a minute, and for every repository it sees pushed reads
the tags that moved and the layers of the new images. With what is left of its request budget it
works through the namespaces Docker Hub has: each one's most pulled repositories with their exact
pull counts, and their tags.

Docker Hub keeps no history of what a tag pointed at; this does, from the day the collector started.
For Docker Hub as it was in May 2020 — every repository, every tag — see
[docker_hub_2020](../docker_hub_2020/), which also seeds this collection's backfill.

- Source: the [Docker Hub API](https://docs.docker.com/reference/api/hub/latest/), anonymously:
  `api/search/v3/catalog/search` (sort by `updated_at`), `v2/namespaces/{ns}/repositories`,
  `v2/namespaces/{ns}/repositories/{repo}/tags`, `v2/repositories/{ns}/{repo}/tags/{tag}/images`
- Coverage: from 2026-12-05, forward. Not a census — see [What is not here](#what-is-not-here)
- Updates: continuous, a daemon (`update/run.sh`); rows appear within about five minutes
- License: Docker Hub's metadata, read through its documented API within its published limits

## Tables

| Table | One row per | Description |
|---|---|---|
| `docker_hub_updates` | push seen in the feed | repository, time of the update, publisher, pull count bucket, architectures |
| `docker_hub_tags` | (tag, digest, push) seen | what a tag pointed at, with every platform image of a multi-platform tag |
| `docker_hub_layers` | platform image digest | its layers: digest, size and the Dockerfile step that made each |
| `docker_hub_repositories` | (repository, time read) | exact pull count, stars, storage size, registration date — a monthly time series |
| `docker_hub_collector` | five minutes of collecting | requests by kind, 429s, errors, what is queued, and how much of the feed was missed |

## How it is collected

Docker Hub allows an anonymous IP 180 requests a minute, search and the v2 API together. The
collector paces itself to 150 (`DOCKER_HUB_RPM`), backs off when the `x-ratelimit-remaining`
header runs low, and sleeps to the reset on a 429. One IP, no account, no tricks: Docker's terms
allow automated access through documented APIs within published limits, and this is that.

The work, highest priority first:

1. **The feed**, once a minute: the 100 newest updates, and the next 100 when the first page does
   not reach back to the previous poll. About 60 repositories are pushed a minute, so the 200
   visible cover two to three minutes; when more than that happen between two polls, the pushes
   in between are missed, and `docker_hub_collector.feed_gap_seconds` says for how long.
2. **Live tags**: the 100 most recently pushed tags of each repository the feed showed, at most
   once per ten minutes per repository (`DOCKER_HUB_REPO_GAP`). Only a tag at a new (digest, push)
   gets a row.
3. **Layers**: for a tag pushed since the previous read, the platform images whose digest is new.
4. **Namespace backfill**: every namespace, read about once a month — the 1.27 million of
   docker_hub_2020, the most pulled first, then any the feed shows.
5. **Tag backfill**: the tags of every repository the namespace backfill finds.

15% of requests (`DOCKER_HUB_BACKFILL_SHARE`) go to the backfill even while live work waits, so it
always moves. The collector's memory — what it has seen, what is queued — is a SQLite database in
`.state/docker_hub/collector`; rows go through spool files that `update/run.sh` inserts every five
minutes. Every table is a ReplacingMergeTree keyed so that re-inserting a file changes nothing.

## What is not here

Anonymous access sets the limits, and they are tight:

- **A namespace's repositories stop at 100.** Docker Hub answers a request past the 100th with
  403 "pagination offset too large for anonymous requests". A namespace with more is read as its
  100 most pulled and its 100 most recently pushed; those rows have `listing_truncated`. Its other
  repositories are here only if they were pushed while the collector watched.
- **A repository's tags stop at 1,000**, the same way. Tags are read newest first, so what is
  missing is the oldest.
- **The backfill is slow.** About 20 namespace or tag pages a minute when live traffic is heavy:
  the 1.27 million seed namespaces take weeks, their repositories' tags months.
- **Layers are read for new pushes only**, not for backfilled tags.
- **No file lists.** The layer table names each layer and the step that made it; what files are in
  it needs the layer itself (a registry blob download), which is out of scope here.
- **Private repositories**, obviously, and pushes the feed moved past (see `feed_gap_seconds`).

## Queries

See [`queries/`](queries/).

## Running it

```
lib/run.sh docker_hub populate   # tables, and the backfill seed from docker_hub_2020
lib/run.sh docker_hub update     # the collector; cron restarts it every minute if it stops
lib/run.sh docker_hub monitor
```
