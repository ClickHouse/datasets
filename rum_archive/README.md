# RUM Archive — what real browsers on real networks experienced, aggregated daily

Real User Monitoring data: what actual browsers on actual networks experienced, aggregated daily
and published openly. ~200 million page loads a day from Akamai mPulse since October 2021,
~4.5 billion a day from Cloudflare since September 2026, and ~160 million third-party resource
fetches a day since October 2023.

- Source: <https://rumarchive.com> — see [datasets](https://rumarchive.com/datasets/) and
  [methodology](https://rumarchive.com/docs/methodology/)
- Coverage: 2021-10-01 to yesterday
- Updates: daily
- License: **CC BY-SA 4.0**. Attribute the RUM Archive and share derivatives alike.

## Tables

| Table | Description |
|---|---|
| `rum_archive_page_loads` | page-load beacons from all five upstream aggregations, stacked and told apart by `feed` |
| `rum_archive_resources` | third-party resource fetches |
| `rum_archive_days` | the load ledger: one row per day-partition, with BigQuery's own row count |

## This is the other half of the picture next to `crux`

They measure the same thing and disagree usefully. CrUX is **Chrome only**, monthly, and keyed by
origin. The RUM Archive is **every browser that runs the vendor's script**, daily, and keyed by a
bucket of dimensions rather than by site — the public feeds are aggregated precisely so that no
individual site is identifiable. So CrUX answers "how fast is example.com" and the RUM Archive
answers "how fast is the web, on Safari, in Brazil, on a phone, last Tuesday" — which CrUX cannot
answer at all.

## A row is not a page load

It is a **count of page loads that shared every dimension on that day**, with the distribution of
each metric attached. `beacons` is how many. Three consequences:

- **Weight every average by its count.** `avg(lcpavg)` treats a bucket of three beacons the same
  as one of three million. Use `sum(lcpavg * lcpcount) / sum(lcpcount)`, as `queries/` does
  throughout.
- Each metric comes as four columns: `<m>avg`, `<m>count`, `<m>histogram` (a compact
  string encoding) and `<m>sumln`, the sum of natural logs — which is what lets you recover a
  geometric mean across buckets rather than only an arithmetic one.
- `beacons` is the page-load count for the bucket; a metric's own `count` is how many of those
  reported *that* metric, and is always smaller.

## `feed` distinguishes five different aggregations — always filter on it

The archive publishes several aggregations of the same underlying beacons: by the usual
dimensions, by user agent, by ASN, and a separate feed for individually-named websites. They are
stacked in one table because the Cloudflare schema is a strict superset of the Akamai one (81
columns shared, 35 added, all flat), so a single sparse table holds every feed without loss.

**Summing across feeds double-counts.** Every query in `queries/` starts with
`WHERE feed = 'akamai'` for that reason. The column is called `feed` and not `source` because the
data has its own `SOURCE` column, meaning the RUM vendor.

A metric a feed does not publish is `NULL`, not zero — the Akamai feed has no INP sub-phase
columns at all, and that is different from having them and seeing nothing.

## Loading

```
lib/run.sh rum_archive populate --local
```

**Not through the `bigquery()` table function.** Measured here, that reads the Akamai page-loads
table at 815 rows/s — 25 days for one table, ~44 days for the six. See
[docs/bigquery-table-function-throughput.md](../docs/bigquery-table-function-throughput.md). The
loader instead has BigQuery export each day-partition to GCS as Parquet (`bq extract`, which runs
server-side in about six seconds a day and is free), reads that back over the S3-compatible
endpoint, and deletes the staging copy immediately. ~1,800 day-partitions, resumable through
`rum_archive_days`.

Credentials are split, and not by choice: ClickHouse reads data as a service account (via
`lib/bigquery-credentials.sh`, which keeps the key out of every query), while `bq` runs as the
logged-in gcloud user, because the service account has no `bigquery.jobs.create` in this project
and so cannot run a query or an extract. Granting it `roles/bigquery.user` would collapse the two.
