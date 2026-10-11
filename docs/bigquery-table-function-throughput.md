# `bigquery()` reads through `tabledata.list`, which makes wide tables unusable

An issue description, ready to hand over. Measured on ClickHouse 26.10.1.1869 (revision 54515,
aarch64) against Google's public `chrome-ux-report` dataset, from a 32-core machine with a
12.4 Gbit/s link. Fourth in the series after
[plain-rewritable-commit-lock.md](plain-rewritable-commit-lock.md),
[atomic-directory-removal.md](atomic-directory-removal.md) and
[shutdown-statistics-cache-deadlock.md](shutdown-statistics-cache-deadlock.md).

## The finding

The `bigquery()` table function reads **23 rows per second** from
`chrome-ux-report.all.202501`, a 26-million-row table. Not 23 thousand. At that rate the table
takes **13 days**, and the 107-table history it belongs to takes roughly three thousand years.

The same table, same function, same credentials, selecting only the `origin` column:
**35,612 rows/s**. The difference is entirely the payload per row.

| what is read | rows/s | note |
|---|---:|---|
| `origin` only | 35,612 | one small string per row |
| every column | **23** | ~12,000 nested JSON objects per row |

This is not the insert path. The 23 rows/s figure is from
`SELECT sum(cityHash64(*)) FROM bigquery(...)` with nothing written anywhere; an
`INSERT ... SELECT` into a MergeTree measured 26 rows/s, i.e. the same thing.

## Why

CrUX rows are wide in a particular way: each carries up to eleven histograms, and a single
largest-contentful-paint histogram is 600 to 1,200 bins of `{start, end, density}`. One row is
about 41 KB in BigQuery's own accounting and around twelve thousand nested JSON objects on the
wire.

`tabledata.list` serves that as row-oriented JSON, one page at a time, each page reached by an
opaque `pageToken` from the previous one. Both halves of that hurt, and a profile of a 77-second
read shows both:

```
secs:          77.6
read_rows:     1922
cpu_secs:      24.6
```

- **12.8 ms of CPU per row.** 24.6 CPU-seconds for 1,922 rows. At roughly a microsecond per
  nested JSON object that is simply the cost of parsing twelve thousand of them per row, and it is
  unavoidable while the transport is JSON. Spread over 77.6 seconds it is 0.32 cores, so whatever
  the thread count, no more than one thread's worth of work is happening at a time.
- **Two thirds of the wall time is not CPU.** The remaining 53 seconds is waiting on sequential
  round trips. Pagination cannot be parallelised: the next request needs the token the current
  response ends with, so a table is one cursor no matter how many cores or how much bandwidth the
  reader has. The 12.4 Gbit/s link sat at about 1 MB/s of useful traffic.

Neither is tunable. `system.settings` contains **no** setting matching `%bigquery%` - there is no
page size, no concurrency, no format choice to reach for.

## What it should be instead

The **BigQuery Storage Read API** exists for exactly this and is what every bulk client uses:

1. **It is column-oriented and binary** - Arrow or Avro record batches rather than per-row JSON.
   For a table of histogram arrays that removes almost all of the 12.8 ms/row parse cost, and it
   lets a projection push down so unread columns never cross the wire at all.
2. **It hands out multiple read streams per session.** `CreateReadSession` returns N streams that
   can be consumed concurrently and independently, which is the thing `tabledata.list` structurally
   cannot do. That is what turns one cursor into `max_threads` cursors.
3. **It is the documented path for reading table data at volume.** `tabledata.list` is documented
   as paginated record access, suitable for browsing results, and it behaves accordingly.

A reasonable shape: keep `tabledata.list` for small reads and for the cases the Storage Read API
does not cover, and use the Storage Read API when one is available, with the stream count tied to
`max_threads`. The function's own documentation already notes that it cannot read views,
materialized views or external tables because of the `tabledata.list` dependency - the Storage
Read API lifts part of that restriction too.

If a full rework is too large, two smaller changes would each help measurably:

- **Parse into columns directly** rather than row objects, and avoid materialising intermediate
  per-row structures for nested arrays. The CPU half of the problem is 32% of wall time here and
  would be most of it on a lower-latency network.
- **Request only the columns the query needs** - the documentation says the column list is already
  passed to `tabledata.list` to pin the schema, so if that is so for projections too then a
  `SELECT origin` is already cheap, which the 35,612 rows/s measurement supports. Then the
  remaining fix is purely the nested-JSON parse and the single cursor.

## For comparison, the path that does work

The same data, exported by BigQuery itself and read back as Parquet:

| | `bigquery()` | `bq extract` to GCS, then `s3()` on Parquet |
|---|---:|---:|
| read rate, all columns | 23 rows/s | **9,423 rows/s** |
| bytes for the 107-month history | ~23 TB of JSON | **~4.5 TB** of Snappy Parquet |
| time to export one 26 M-row table | n/a | **13 s** |

`bq extract` of `chrome-ux-report.all.202501` finished in 13 seconds and produced 55 GiB of Parquet
in 10,325 files. The gap is 410x on read rate, and the export step itself is free. That is the
measure of how much is being left on the table: BigQuery can clearly produce this data quickly, and
`tabledata.list` is the only reason ClickHouse cannot consume it quickly.

## What is inferred rather than observed

The rates, the CPU profile, the absence of settings and the Parquet comparison are all measured
here. The attribution of the non-CPU time specifically to pagination round trips is inference from
the API's design - the profile records no network-wait breakdown for this code path
(`NetworkReceiveElapsedMicroseconds` is zero, which is itself worth a look, since the time is
plainly being spent somewhere) and the per-request timings were not instrumented. A reproducer
should confirm it by counting HTTP requests and their latency.

## Reproducing

Any wide BigQuery table with deeply nested repeated fields will do; CrUX is public and extreme
enough to make it obvious:

```sql
-- credentials: a service account key, via a named collection
SELECT count() FROM (SELECT origin FROM bigquery(bq, dataset='all', table='202501') LIMIT 20000);
-- fast

SELECT sum(cityHash64(*)) FROM bigquery(bq, dataset='all', table='202501');
-- 23 rows/s; kill it after a minute and read ProfileEvents from system.query_log
```

Note that a `LIMIT` makes this look fine: the documentation says the read stops at the first page
boundary past the limit, so a `LIMIT 20000` measures one page's latency and reports a throughput
around 7,800 rows/s that the unbounded read never comes close to. Benchmark without one.
