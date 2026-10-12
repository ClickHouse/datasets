# CrUX — the Chrome User Experience Report

Real-user performance for every origin Chrome has enough traffic to measure, every month since
October 2017. **107 months, 2,188,400,194 rows**, with the full histogram of every metric rather
than a summary.

- Source: <https://developer.chrome.com/docs/crux/bigquery> (`chrome-ux-report` on BigQuery)
- Coverage: 2017-10 to the latest published month
- Updates: monthly, on the 15th — CrUX publishes on the second Tuesday of the following month
- License: CC BY 4.0, per [Google's terms](https://developer.chrome.com/docs/crux/methodology)

## Tables

| Table | Description |
|---|---|
| `crux_origins` | one origin, month, form factor and connection type, with every metric's histogram |
| `crux_months` | the load ledger: one row per month, with BigQuery's own row count |

## The histograms are the point

CrUX's API and every third-party view hand you the p75 and the good/needs-improvement/poor split.
This is the distribution those are computed from. You can ask for any percentile, compare whole
shapes between months, or watch a bimodal site separate into its fast and slow populations.

An LCP histogram is 600–1,200 bins of 100 ms; CLS is 20 bins of 0.05. Each metric is stored as
`Nested(start, end, density)`, so `largest_contentful_paint.density` is an array and
`arraySum(arrayFilter((d, e) -> e <= 2500, lcp.density, lcp.end))` is the share of loads under
2.5 seconds. `queries/` works that way throughout.

## One sparse table across eight years of schema churn

CrUX has changed shape constantly, and three metrics moved house mid-life. Everything lands in
one table, with an empty array where a metric did not exist yet — which is **not** the same as a
metric that existed and had no data.

| metric | where it lived |
|---|---|
| CLS | `experimental.cumulative_layout_shift` (201905–202110) → `layout_instability.…` (201911–) |
| FID | `experimental.first_input_delay` (201806–201910) → `first_input.delay` (201911–202408) → gone |
| INP | `experimental.responsiveness` (202202–202204) → `experimental.interaction_to_next_paint` (202204–202306) → top-level (202304–) |
| uncapped CLS | `experimental.uncapped_cumulative_layout_shift`, six months of 2021 only |

`projection.py` reads each month's real schema and resolves the chain. It checks *inside*
`experimental` rather than trusting the column's presence: 201904 has the column and none of its
members, which is a difference that otherwise fails the month.

Two more things the data does rather than the documentation: `effective_connection_type` stops
being populated well before it is removed — in 202501 the column is present and entirely NULL —
and `rank` is a top-N bucket (1000, 10000, …), not a position.

## Loading

```
lib/run.sh crux populate --local
```

**Not through the `bigquery()` table function.** Measured here, that reads a CrUX month at
**23 rows/s** — a row carries about twelve thousand nested JSON objects, and `tabledata.list`
serves them as row-oriented JSON over sequential pagination. One month would take thirteen days
and the history roughly three thousand years. See
[docs/bigquery-table-function-throughput.md](../docs/bigquery-table-function-throughput.md),
written up for upstream.

So BigQuery exports each month to GCS as Parquet instead — `bq extract` runs server-side, is
free, and took **13 seconds** for a 26-million-row month — and ClickHouse reads it back at
**9,423 rows/s**, 410× faster. The staging copy is deleted as soon as the month is in. Parquet is
also much smaller than the JSON: 55 GiB for a month BigQuery accounts as 1,075 GB, so the archive
moves about 4.5 TB rather than 23 TB. Egress is billed to the service account's project.

Credentials are split, and not by choice: ClickHouse reads as a service account
(`lib/bigquery-credentials.sh` keeps the key out of every query), while `bq` runs as the
logged-in gcloud user, because the service account has no `bigquery.jobs.create` in this project.
