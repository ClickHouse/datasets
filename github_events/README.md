# GitHub events — an archive for the past, a collector for the present

Every public event on GitHub since 2011 (stars, pushes, issues, pull requests, comments, reviews,
releases, forks, …), flattened into one wide table with the most useful payload fields and the
numeric id of every entity involved.

- History: [GH Archive](https://www.gharchive.org/) hourly files, 2011-02 onwards, mirrored at
  `https://clickhouse-public-datasets.s3.amazonaws.com/gharchive/original/` from 2015-01
- Present: **our own collector**, polling `https://api.github.com/events` continuously
- Raw hourly files mirrored at `raw/github_events/gharchive/<year>/`
- Explorer with many more queries: https://github.com/ClickHouse/github-explorer

## Why we collect it ourselves

GH Archive has been losing events since about the start of 2026
([#310](https://github.com/igrigorik/gharchive.org/issues/310),
[#312](https://github.com/igrigorik/gharchive.org/issues/312),
[#320](https://github.com/igrigorik/gharchive.org/issues/320),
[#323](https://github.com/igrigorik/gharchive.org/issues/323)) and by October the loss is most of
the data — for 2026-10-21 hour 0 its file holds 11.5 MB where a full capture of that hour runs to
hundreds of megabytes. It remains the only public record of the *past*, so it stays. For anything
current, this dataset polls GitHub's firehose directly.

`source` says which one a row came from, and they are deduplicated **in one direction only**: an
archive file loaded after the fact never overwrites what the collector already captured. So for
any hour the collector was running:

| | |
|---|---|
| `source = 'firehose'` | the collector saw it |
| `source = 'gharchive'` | **only the archive** had it — the collector missed it |
| `source = 'none'` | marker row for an hour GH Archive never published |

and the archive's own shortfall is the other direction — events the collector has that the file
did not contain. `queries/07` computes both.

## ⚠ The collector needs a token

Everything below is measured, not assumed (2026-10-23):

- **100 events a page, and three pages.** Page 1's `Link` header says `rel="last"` is page 3.
  300 events is the entire buffer the API will ever show. There is no cursor and no replay: an
  event that ages out before we poll is gone for good.
- **`x-poll-interval: 60`.** GitHub asks for one poll a minute. A minute of GitHub is thousands
  of events against a 300-event buffer, so honouring it would capture a percent or two. The
  collector does not honour it; it stays inside the rate limit instead, which is the real
  constraint.
- **A 304 still costs a request.** This is widely believed to be free and it is not — measured
  unauthenticated, `x-ratelimit-remaining` went 58 → 57 on a conditional request that returned
  304. ETags here save bandwidth and parsing, not quota.
- **60 requests an hour unauthenticated, 5,000 with a token.** Sixty an hour *is* one a minute.

So put one or more tokens in `GITHUB_TOKENS` (comma or space separated) in `config.env`. The
collector spends from whichever token has the most quota left and never exceeds it. Without one
it still runs and still inserts, and says so plainly — in the log, in
`github_events_firehose.authenticated`, and as a failed monitor check.

## How the collector works

[`collect.py`](collect.py), about 240 lines, reimplemented from scratch rather than ported:

1. Fetch page 1 with its ETag. Every event not already seen goes in the batch.
2. **If page 1 was entirely new, fetch page 2** — the window moved further than one page. Same
   for page 3. So it is one request per cycle in the steady state and deepens by itself exactly
   when it is falling behind.
3. That same signal drives the interval: a cycle that found **no overlap at all** is a cycle that
   lost events, and the poll halves its interval; a cycle that was mostly overlap is wasting
   quota and slows down. It is never faster than the remaining quota can sustain until reset.
4. Batches are cut at `GHE_FLUSH_EVENTS` or `GHE_FLUSH_SECONDS` and piped to a generated wrapper.

**It transforms nothing.** The batch is the raw event JSON exactly as GitHub sent it, handed
through `input()` to the *same* SQL the hourly archive loader uses — so the eighty columns are
derived in one place and the firehose cannot drift from the files.

One daemon runs both halves: the collector is a child process that is never paused, and the
parent does an archive pass between naps and restarts the child if it dies.

```
github_events/populate/run.sh   # 2015-01 onwards by month, from the S3 mirror
github_events/update/run.sh     # the daemon: collector + hourly archive catch-up
```

## Knowing whether it is keeping up

The whole GH Archive story is about loss nobody noticed for months. So the collector writes
`github_events_firehose` every minute, and `queries/09` is the query that says whether to believe
the data.

`lost_ground_cycles` is the number that matters: a poll returning events we already had missed
nothing in between; a poll where *every* event is new means the window moved further than we
could see. A persistent non-zero count means the collector has run out of room — the rate limit
or the three-page ceiling.

The archive half has its own ledger in `github_events_hours`, and its cursor **looks for the
first hole rather than the high-water mark**, so an hour that was ever missed is retried instead
of becoming a permanent gap.

## Tables

| Table | Rows | Description |
|---|---|---|
| `github_events` | 7 B+ | One row per event; `file_time` is its hour, `created_at` the event time |
| `github_events_hours` | one per hour | What each archive file held and how much of it was new |
| `github_events_firehose` | one per minute | Collector health: cycles, overlap, quota, whether it kept up |

## The ids

Every entity carries its numeric id, because **a login is not an identity** — users are renamed
and repositories transferred, and only the id is stable: `id` (the event), `actor_id`, `repo_id`,
`org_id`, `creator_user_id`, `issue_id`, `pull_request_id`, `comment_id`,
`comment_in_reply_to_id`, `comment_review_id`, `review_id`, `release_id`, `release_author_id`,
`push_id`, `member_id`, `forkee_id`, `milestone_id`, `assignee_id`, `assignee_ids`, `label_ids`,
`requested_reviewer_ids`, `requested_team_ids`, `head_repo_id`, `base_repo_id`, `merged_by_id`.

`gravatar_id` (always empty) and `node_id` (base64 of type + id) are deliberately absent.
**`id` is 0 for 2012 through 2014** — GH Archive's old format carries no event id at all.

## GitHub shrank the payloads, and some columns died with it

Per GitHub's [changelog of 2025-08-08](https://github.blog/changelog/2025-08-08-upcoming-changes-to-github-events-api-payloads/),
PushEvent no longer carries its commit list or counts, and PullRequestEvent lost most of its
fields — over 400 down to about 60, including `payload.pull_request.body`. So `push_size`,
`push_distinct_size`, `commits`, `additions`, `deletions`, `changed_files` and much of `body` are
populated for older rows and empty for recent ones. That is the source changing, not the loader
losing them.

## The enum columns fall back rather than fail

GitHub keeps adding verbs — one recent hour alone carries `action = 'updated'` and `'dismissed'`,
neither of which the original enum had. An hourly cron that dies on a new verb is worse than one
that records it as the fallback, so anything outside the enum clamps to `none` (or `Event`,
`unknown`, `NONE`) and the monitor counts those rows.

## Example queries

See [`queries/`](queries/).
