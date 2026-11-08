# Hacker News — every story, comment, poll and job ever posted

All items ever posted on [Hacker News](https://news.ycombinator.com/) (stories, comments, polls, jobs, about
45 million as of 2026), kept current by a live updater that follows the official
[Firebase API](https://github.com/HackerNews/API): the `updates.json` feed is polled every second and every
changed item, changed profile and the six front-page lists are recorded. A separate table carries sentence
embeddings of 28.7 M posts for vector search.

- Source: https://hacker-news.firebaseio.com/v0/ (items, users, updates, top/new/best/ask/show/job lists);
  historical bootstrap from https://datasets-documentation.s3.eu-west-3.amazonaws.com/hackernews/
- Updates: continuous (daemon), typically a few seconds behind the site

## Tables

| Table | Rows | Description |
|---|---|---|
| `hackernews` | 45 M | Latest version of every item (ReplacingMergeTree by `update_time`; use `FINAL`); `root_id` = the thread's story |
| `hackernews_parent_links` | 45 M | (id, parent) of every item: the source of the dictionary |
| `hackernews_parents` | dictionary | Hierarchical dictionary id -> parent over all items: `dictGetHierarchy`, `dictIsIn` |
| `hackernews_changes` | growing | Every observed version of an item (edits, score and comment-count changes) |
| `hackernews_users` | ~1 M | Latest observed profile of users seen in the update feed |
| `hackernews_top` | growing | Snapshots of the ranked id lists of top/new/best/ask/show/job, every ~30 s |

## Example queries

See [`queries/`](queries/): ClickHouse mentions over time, top commenters, how long stories stay on the
front page, score trajectories, the largest threads by `root_id`, and thread depth via the dictionary.

`root_id` is resolved when a row is inserted: the last element of `dictGetHierarchy('datasets.hackernews_parents', parent)`
(the parent itself if the dictionary does not know it yet); a story is its own root.
The dictionary refreshes incrementally every minute from `hackernews_parent_links`, so a reply to a reply on a story that is
less than a minute old may temporarily get its parent instead of the story as root. Attaching the whole database
gives you the dictionary too (it loads 45 M parent links, about 1 GB of memory, on first use).
