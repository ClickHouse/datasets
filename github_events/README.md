# GitHub events (GH Archive)

Every public event on GitHub since February 2011 (stars, pushes, issues, pull requests, comments, reviews,
releases, forks, ...) as recorded by [GH Archive](https://www.gharchive.org/), flattened into one wide table
with the most useful payload fields: over 7 billion events, growing by about 6 million per hour.

- Source: https://data.gharchive.org/ (hourly JSON files); backfill from the mirror
  https://clickhouse-public-datasets.s3.amazonaws.com/gharchive/original/
- Raw hourly files mirrored at `raw/github_events/gharchive/<year>/`
- Updates: hourly, 1-2 hours behind GH Archive
- Explorer with many more queries: https://github.com/ClickHouse/github-explorer

## Tables

| Table | Rows | Description |
|---|---|---|
| `github_events` | 7 B+ | One row per event; `file_time` is the hour of the source file, `created_at` the event time |

## Example queries

See [`queries/`](queries/).
