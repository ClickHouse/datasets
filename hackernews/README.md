# Hacker News

All items ever posted on [Hacker News](https://news.ycombinator.com/) (stories, comments, polls, jobs, about
45 million as of 2026), kept current by a live updater that follows the official
[Firebase API](https://github.com/HackerNews/API): the `updates.json` feed is polled every second and every
changed item, changed profile and the six front-page lists are recorded. A separate table carries sentence
embeddings of 28.7 M posts for vector search.

- Source: https://hacker-news.firebaseio.com/v0/ (items, users, updates, top/new/best/ask/show/job lists);
  historical bootstrap from https://datasets-documentation.s3.eu-west-3.amazonaws.com/hackernews/;
  embeddings from https://clickhouse-datasets.s3.amazonaws.com/hackernews-miniLM/
- Updates: continuous (daemon), typically a few seconds behind the site

## Tables

| Table | Rows | Description |
|---|---|---|
| `hackernews` | 45 M | Latest version of every item (ReplacingMergeTree by `update_time`; use `FINAL`) |
| `hackernews_changes` | growing | Every observed version of an item (edits, score and comment-count changes) |
| `hackernews_users` | ~1 M | Latest observed profile of users seen in the update feed |
| `hackernews_top` | growing | Snapshots of the ranked id lists of top/new/best/ask/show/job, every ~30 s |
| `hackernews_vectors` | 28.7 M | Posts with 384-dim all-MiniLM-L6-v2 embeddings, HNSW index |

## Example queries

See [`queries/`](queries/): ClickHouse mentions over time, top commenters, how long stories stay on the
front page, score trajectories, and semantic search.
