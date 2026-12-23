# Hacker News — every story, comment, poll and job ever posted

All items ever posted on [Hacker News](https://news.ycombinator.com/) (stories, comments, polls, jobs, about
51 million as of December 2026), kept current by a live updater that follows the official
[Firebase API](https://github.com/HackerNews/API): the `updates.json` feed is polled every second and every
changed item, changed profile and the six front-page lists are recorded.

- Source: https://hacker-news.firebaseio.com/v0/ (items, users, updates, top/new/best/ask/show/job lists);
  the history is copied from the table ClickHouse publishes for it, announced in
  [ClickHouse/ClickHouse#29693](https://github.com/ClickHouse/ClickHouse/issues/29693) - a
  ReplacingMergeTree attachable read-only from
  `https://clicklake-test-2.s3.eu-central-1.amazonaws.com/`, 46,217,818 items to 2026-10-28 when
  this was loaded. Everything after that is fetched from the API id by id, and the live updater
  takes over from there. The version history before 2026-11-15, and four million items the published
  history lacked, come from the older collector behind play.clickhouse.com (see below)
- Updates: continuous (daemon), typically a few seconds behind the site

## Tables

| Table | Rows | Description |
|---|---|---|
| `hackernews` | 51 M | Latest version of every item (ReplacingMergeTree by `update_time`; use `FINAL`); `root_id` = the thread's story |
| `hackernews_parent_links` | 51 M | (id, parent) of every item: the source of the dictionary |
| `hackernews_parents` | dictionary | Hierarchical dictionary id -> parent over all items: `dictGetHierarchy`, `dictIsIn` |
| `hackernews_changes` | 100+ M | Every observed version of an item since April 2024 (edits, score and comment-count changes) |
| `hackernews_users` | 2.3 M | Latest observed profile of every user seen in the update feed |
| `hackernews_user_changes` | 32+ M | Every observed version of a profile since April 2024: karma, about, submissions |
| `hackernews_top` | 11.6+ M | Snapshots of the ranked id lists of top/new/best/ask/show/job since April 2024, every ~30 s |

## The history and its gaps

Two collectors followed the same feed. The one behind play.clickhouse.com ran from 2024-04-06; the updater here has run
since 2026-11-15. [`play/run.sh`](play/run.sh) merged the first into the second on 2026-12-22. From 2026-11-15 on, only the
versions the updater had missed were added, so the two do not double each other.

A version is recorded when the feed names an item, not only when something visible changed: about 60% of consecutive
versions are identical. Deduplicate by content when counting edits.

Nothing was recorded while neither collector ran:

| From | To | |
|---|---|---|
| 2024-04-23 17:00 | 2024-04-24 23:00 | 1 day |
| 2025-05-22 22:00 | 2025-05-27 11:00 | 5 days |
| 2025-06-01 14:00 | 2025-06-02 00:00 | 10 hours |
| 2025-06-05 16:00 | 2025-06-06 18:00 | 1 day |
| 2025-08-01 07:00 | 2025-11-06 01:00 | 3 months |
| 2025-12-26 08:00 | 2026-06-04 06:00 | 5 months |

Items posted in those gaps are all in `hackernews`; what is missing is how they changed.

## Example queries

See [`queries/`](queries/): ClickHouse mentions over time, top commenters, how long stories stay on the
front page, score trajectories, karma over time, the largest threads by `root_id`, and thread depth via the dictionary.

[`12_score_heatmap.sql`](queries/12_score_heatmap.sql) draws how fast the stories on the front page collect points: a row
per story, a cell per hour of the last two days, from black (none) through red and yellow to white (300 points an hour).
The server renders all of it, text included. On 2026-12-22:

![Points gained per hour by the stories on the front page](images/score-heatmap.png)

`root_id` is resolved when a row is inserted: the last element of `dictGetHierarchy('datasets.hackernews_parents', parent)`
(the parent itself if the dictionary does not know it yet); a story is its own root.
The dictionary refreshes incrementally every minute from `hackernews_parent_links`, so a reply to a reply on a story that is
less than a minute old may temporarily get its parent instead of the story as root. Attaching the whole database
gives you the dictionary too (it loads 51 M parent links, about 1 GB of memory, on first use).
