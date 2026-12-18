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

- **100 events a page, and three pages — the server's limit, not ours.** Page 4 answers
  **HTTP 422**: *"In order to keep the API fast for everyone, pagination is limited for this
  resource."* And `per_page` does not raise it — asking for 300 returns 100 and still reports
  `rel="last"` as page 3. (That is why gharchive's own `PAGE_LIMIT` went from 500 to 100 "per
  GitHub API requirements".) So 300 events is the entire buffer the API will ever show, and
  there is no cursor and no replay: an event that ages out before we poll is gone for good.
  The collector reads the ceiling from the `Link` header rather than hardcoding it, so if
  GitHub ever moves it in either direction we follow without an edit.
- **`x-poll-interval: 60`.** GitHub asks for one poll a minute. A minute of GitHub is thousands
  of events against a 300-event buffer, so honouring it would capture a percent or two. The
  collector does not honour it; it stays inside the rate limit instead, which is the real
  constraint.
- **A 304 still costs a request.** This is widely believed to be free and it is not — measured
  unauthenticated, `x-ratelimit-remaining` went 58 → 57 on a conditional request that returned
  304. ETags here save bandwidth and parsing, not quota.
- **60 requests an hour unauthenticated, 5,000 with a token.** Sixty an hour *is* one a minute.

So put one or more tokens in `GITHUB_TOKENS` (comma or space separated) in `config.env`.

### Which token, and what permissions

**A classic personal access token with no scopes ticked at all.** `/events` returns public data,
so authentication here buys nothing but the rate limit — there is no scope that grants more
events, and granting any only widens what a leaked token could do. Fine-grained PATs and GitHub
App installation tokens work too (both were exercised in
[#312](https://github.com/igrigorik/gharchive.org/issues/312)); classic is suggested only because
it has the fewest ways to be subtly wrong for a public endpoint.

| | |
|---|---|
| Type | Classic PAT (`ghp_…`); fine-grained or App installation also fine |
| Scopes / permissions | **None.** Tick nothing |
| Expiry | As long as you can. An expired token is the quiet failure mode — see below |

**More tokens only help if they are from different accounts.** GitHub's primary rate limit is
**per user**, not per token: five tokens from one account share one pool of 5,000 requests an
hour. `GITHUB_TOKENS` is plural because separate accounts (or separate App installations) do
multiply the budget — the collector spends from whichever has the most quota left.

**One token is enough.** Page 1 holds 100 events, which at the rate GitHub actually emits is a
second or two of buffer, so the collector settles at roughly a one-second poll — about 3,600
requests an hour against a 5,000 budget, with the rest as headroom for the cycles where it has to
reach for pages 2 and 3. A second account's token turns that headroom from comfortable into
generous; it is not required.

**The GitHub App is what makes the capture complete.** When `CLICKHOUSE_GITHUB_APP_ID` and
`CLICKHOUSE_GITHUB_APP_KEY` are set (the clickhouse_github App), the collector mints an
installation token and adds it to the pool. Its REST pool is its own - 15,000 requests an hour
for the ClickHouse organisation, separate from the GraphQL pool clickhouse_github spends - and it
is refreshed in the background before each hourly expiry. `GHE_APP_RESERVE` (500 an hour) is held
back for anything else using the installation. Measured on 2026-12-18: with ~20,000 requests an
hour a sweep goes out every ~0.5 s, one sweep in 1,080 lost ground (against 40-50% at the 1.95 s
that 5,540 an hour buys), and the capture held 99.99% of what OpenDigger's archive had for the
same minutes. The sweeps have to be pipelined to get there - a request takes ~1.7 s - which is
why up to `GHE_MAX_SWEEPS` (8) are in flight at once.

**An expired token is the failure mode to watch**, because it still looks like a token from here.
The collector now treats HTTP 401 specially: it logs `CAPTURING NOTHING until GITHUB_TOKENS is
fixed`, and `github_events_firehose.authenticated` flips to 0 for that minute even though a token
is configured — so the monitor's "the collector is authenticated" check fails rather than the
dataset quietly thinning out.

Without any token it still runs and still inserts, and says so plainly — in the log, in
`github_events_firehose.authenticated`, and as a failed monitor check.

## How the collector works

[`collect.py`](collect.py), about 240 lines, reimplemented from scratch rather than ported:

1. Fetch page 1 with its ETag. Every event not already seen goes in the batch.
2. **If page 1 was entirely new, fetch page 2** — the window moved further than one page. Same
   for page 3, and for any further page the `Link` header advertises. So it is one request per
   cycle in the steady state and deepens by itself exactly when it is falling behind.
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
github_events/history/run.sh    # GH Archive's past, 2011-02 to 2026-08, month by month, beside the daemon
```

`history` and the daemon split the timeline at 2026-09-01 (`GHE_HISTORY_UNTIL` /
`GHE_HOURLY_FROM`): history loads whole months below it from the S3 mirror (2015 onwards) and
data.gharchive.org (2011-2014, whose old format it reads with `actor` as a string), the daemon's
archive pass never looks below it. History resumes by itself: a month already in the table is
skipped.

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
| `deleted_actors` | a handful | Accounts removed at their request; see below |
| `deleted_repos` | a handful | Repositories removed at their request; see below |

## Deletion requests

An account or repository that asks to be removed is listed in
[`deleted_actors.tsv`](deleted_actors.tsv) or [`deleted_repos.tsv`](deleted_repos.tsv), and the
loaders copy the lists into the `deleted_actors` and `deleted_repos` tables.

- An **actor** entry removes events by the account (`actor_login`), events adding or removing it
  as a member (`member_login`), and every event in a repository it owns (`repo_name` starting with
  `<login>/`).
- A **repository** entry removes events whose `repo_name` is exactly that `owner/name`.

Matching ignores case, as GitHub does. Every insert into `github_events` (backfill, hourly
archive and firehose) filters against the tables, so an entry stops new data as soon as it is
synced, within one archive pass of the daemon. To remove what was already loaded:

```
# add the entry to the .tsv, merge, then:
lib/run.sh github_events purge --local   # ALTER TABLE ... DELETE, verified afterwards
lib/publish.sh                           # no arguments - moves readers onto the rewritten parts
```

The monitor fails while any matching row remains, or while an entry in a file is missing from its
table.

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
