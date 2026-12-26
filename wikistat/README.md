# Wikipedia pageviews — hourly counts for every page since 2015, half a trillion rows

Hourly view counts of every page of every Wikimedia project from May 2015 to now: about half a trillion
rows, one of the largest public time series. Each row is (hour, project, subproject, page path, hits).

- Source: https://dumps.wikimedia.org/other/pageviews/ (hourly gzip files); backfill from the S3 mirror
  https://clickhouse-public-datasets.s3.amazonaws.com/wikistat/original/
- Raw hourly files mirrored at `raw/wikistat/pageviews/<year>/<year-month>/`
- Updates: hourly, 1-2 hours behind Wikimedia
- Talk: https://presentations.clickhouse.com/fosdem2023/ (FOSDEM 2023)

## Tables

| Table | Rows | Description |
|---|---|---|
| `wikistat` | 500 B | Hourly pageviews; `project` is the language ('en'), `subproject` the site ('m' for mobile, '' for desktop, 'b' wikibooks, ...) |

### Daily, monthly and total counts

The table is sorted by page, so the history of one page is a fast lookup. For questions across pages it
has three projections with the hits already summed per page. ClickHouse picks one by itself, but only when
the query uses the same expression over `time`:

| Projection | Used by |
|---|---|
| `by_day` | `WHERE toDate(time) = '2026-12-01'`, `GROUP BY toDate(time)` |
| `by_month` | `WHERE toStartOfMonth(time) = '2026-12-01'`, `GROUP BY toStartOfMonth(time)` |
| `total` | `sum(hits)` by `project`, `subproject` or `path`, with no condition on `time` |

A range over `time` itself, such as `time >= '2026-12-01'`, reads the hourly rows.
So does a bare `today()` or `yesterday()` in the condition; put it in a subquery: `toDate(time) = (SELECT yesterday())`.

## Example queries

See [`queries/`](queries/): top pages, page history, trending pages, per-language daily patterns, a monthly trend chart drawn as a PNG,
and a heatmap of the top 100 topics of the last year by day.
