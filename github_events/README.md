# GitHub events — merged from two archives

Every public event on GitHub since 2011 (stars, pushes, issues, pull requests, comments, reviews,
releases, forks, …), flattened into one wide table with the most useful payload fields and the
numeric id of every entity involved.

- Sources: [GH Archive](https://www.gharchive.org/) (`https://data.gharchive.org/`, 2011-02
  onwards) **and** [OpenDigger](https://open-digger.cn)
  (`https://gharchive.open-digger.cn/`, 2026-09-06 onwards)
- Backfill mirror for GH Archive: `https://clickhouse-public-datasets.s3.amazonaws.com/gharchive/original/`
  (2015-01 onwards — it does not go back to 2011)
- Raw hourly files mirrored at `raw/github_events/gharchive/<year>/` and
  `raw/github_events/opendigger/<year>/`
- Updates: hourly, 1–2 hours behind
- Explorer with many more queries: https://github.com/ClickHouse/github-explorer

## Why there are two archives

GH Archive has been losing events since about the start of 2026
([#310](https://github.com/igrigorik/gharchive.org/issues/310),
[#320](https://github.com/igrigorik/gharchive.org/issues/320),
[#323](https://github.com/igrigorik/gharchive.org/issues/323)) and by October the loss is most of
the data. Measured file sizes for the same hour:

| hour | GH Archive | OpenDigger | ratio |
|---|---|---|---|
| 2026-09-06 02 | 74.5 MB | 201.1 MB | 2.7× |
| 2026-09-20 12 | 17.8 MB | 256.4 MB | 14.4× |
| 2026-10-01 05 | 20.1 MB | 282.5 MB | 14.1× |
| 2026-10-10 18 | 11.4 MB | 469.0 MB | 41.2× |
| 2026-10-18 03 | 11.4 MB | 330.9 MB | 28.9× |
| 2026-10-21 00 | 11.5 MB | 433.2 MB | 37.6× |

OpenDigger polls the same public Events API with an adaptive interval and publishes hourly files
under the identical `YYYY-MM-DD-H.json.gz` convention, so the two can be merged file for file.

## How the merge works

Hour by hour, on the event `id`. Every GH Archive row is kept; an OpenDigger row is kept only
when GH Archive does not already have that id. **`source` is therefore biased on purpose** —
where both archives had the event, the row says `gharchive`. So:

```sql
-- How much of GitHub's activity GH Archive alone would have missed.
SELECT toDate(file_time) AS day,
       round(100 * countIf(source = 'opendigger') / count(), 1) AS pct_only_opendigger
FROM datasets.github_events
WHERE file_time >= '2026-09-06' GROUP BY day ORDER BY day
```

`source = 'opendigger'` means *this event is missing from GH Archive*. That is the measurement
the merge exists to make, and it is why the preference is not symmetric.

Per-hour accounting — what each archive offered, how much they overlapped, what was kept — is in
`github_events_hours`.

## ⚠ OpenDigger is served at about 3 KB/s, and that governs everything

Its maintainer moved the archive off object storage onto a single instance **capped at 5 Mbit/s
shared between all users**, because the egress bill was unsustainable, and said the cap is not
temporary. Measured from here on 2026-10-22: **2,727 and 3,330 bytes per second**, sustained,
with the connection saturated.

At that rate one 433 MB hourly file takes **about 36 hours**, and the 2026-09-06 → now backfill
(~1,100 hours, ~330 GB) is **not achievable** until the hosting changes.

So the loader never blocks on it:

- each hour gets a time budget (`GHE_OD_TIMEOUT`, default 5,400 s) on **one** connection;
- an hour OpenDigger cannot serve is loaded from GH Archive alone and flagged
  `opendigger_pending` in the ledger;
- `backfill-opendigger/run.sh` revisits those hours, oldest first, for as long as you let it run.

**Do not raise `GHE_OD_JOBS`.** It is pinned to 1. The pipe is shared with every other consumer
of this archive and is already saturated; parallel connections take throughput from them, not
from spare capacity.

Every OpenDigger file that *is* fetched is mirrored to `raw/github_events/opendigger/<year>/` in
this project's R2 bucket, which serves anonymously with no egress charge — the arrangement
[suggested in #323](https://github.com/igrigorik/gharchive.org/issues/323) when the hosting cost
came up.

## Tables

| Table | Rows | Description |
|---|---|---|
| `github_events` | 7 B+ | One row per event; `file_time` is the hour of the source file, `created_at` the event time |
| `github_events_hours` | one per hour | What each archive had for that hour, the overlap, and what was kept |

## The ids

Every entity the table flattens now carries its numeric id, because **a login is not an
identity**: users are renamed and repositories are transferred, and only the id is stable.

`id` (the event), `actor_id`, `repo_id`, `org_id`, `creator_user_id`, `issue_id`,
`pull_request_id`, `comment_id`, `comment_in_reply_to_id`, `comment_review_id`, `review_id`,
`release_id`, `release_author_id`, `push_id`, `member_id`, `forkee_id`, `milestone_id`,
`assignee_id`, `assignee_ids`, `label_ids`, `requested_reviewer_ids`, `requested_team_ids`,
`head_repo_id`, `base_repo_id`, `merged_by_id`.

Two are deliberately absent: `gravatar_id` is an empty string on every modern event, and
`node_id` is a base64 re-encoding of the type and the number already here.

**`id` is 0 for 2012 through 2014.** GH Archive's old format (`actor_attributes`/`repository`)
carries no event id at all. February 2011 has one and so does everything from 2015, so
deduplication works wherever it is needed — the second archive only starts in 2026.

## The enum columns fall back rather than fail

GitHub keeps adding verbs: this hour alone carries `action = 'updated'` and `'dismissed'`, neither
of which the original enum had. An hourly cron that dies on a new verb is worse than one that
records it as the fallback, so the loader clamps anything outside the enum to `none` (or `Event`,
`unknown`, `NONE`) and the monitor counts those rows — a new verb appears as a number rather than
as silence.

## Loading

```
github_events/populate/run.sh            # 2015-01 .. 2026-08 by month, from the S3 mirror
github_events/update/run.sh              # hour by hour from here, merging both archives
github_events/backfill-opendigger/run.sh # top up the hours OpenDigger could not serve in time
```

`populate` stops where the merge begins, at the month before OpenDigger starts, and hands over to
`update`; loading those months single-sourced and merging them later would mean redoing them.
`GHE_FROM` and `GHE_UNTIL` run `update` over an explicit window instead of resuming from
`max(file_time)`.

## Example queries

See [`queries/`](queries/).
