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

## Example queries

See [`queries/`](queries/): top pages, page history, trending pages, per-language daily patterns, a monthly trend chart drawn as a PNG,
and a heatmap of the top 100 topics of the last year by day.
