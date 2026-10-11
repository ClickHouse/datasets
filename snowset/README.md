# Snowset — Snowflake query statistics

Every query that ran on Snowflake over fourteen days in 2018 — **~70 million of them, from all
customers** — with the complete per-query resource profile behind each one. Published with
*Building An Elastic Query Engine on Disaggregated Storage* (NSDI 2020).

Most query logs tell you how long something took. This one tells you where the time went. Ninety-odd
counters per query split the work across CPU, local SSD, S3 and the network, and split the *blocked*
time by what it was blocked on. `prof_cpu` against `prof_persistent_read_s3` against
`prof_data_exchange_net` says whether a query was compute-bound, bound on remote storage, or bound
on shuffling intermediate data between workers — and the `*_rso` columns break the same time down
by relational operator.

- Source: <https://github.com/resource-disaggregation/snowset>
- Paper: [Building An Elastic Query Engine on Disaggregated Storage](https://www.usenix.org/conference/nsdi20/presentation/vuppalapati) (NSDI '20)
- Coverage: 2018-02-21 to 2018-03-07, all Snowflake customers
- Updates: none — a fixed published snapshot
- License: Apache 2.0

## Tables

| Table | Rows | Description |
|---|---|---|
| `snowset_queries` | ~70 million | one query: 92 columns of timings, bytes, requests and blocked time |
| `snowset_query_seconds` | 801,891,730 | one row per second that a query was alive |

## Why there are two tables

`snowset_queries` says a query started at T and ended at T+37s. `snowset_query_seconds` has already
done the expansion — thirty-eight rows, one per second. That turns "how many queries were running
at 14:44:02" and "what did this warehouse's concurrency look like over the fortnight" into a
`GROUP BY` instead of an interval join against seventy million rows. Snowflake published it
separately for that reason, and `queries/03_concurrency_over_time.sql` is the shape it is for.

It carries no measurements of its own. Join on `query_id` for anything beyond "was it running".

## The schema does not match the documentation

The repository's `schema.md` lists 92 columns and the CSV has 92 columns, but they are not the same
92. The data carries `compilationTime`, `ioRemoteExternalReadBytes` and
`ioRemoteExternalReadRequests`; the documentation instead lists `profOtherRso`,
`readBytesRemoteExternal` and `readRequestsRemoteExternal`.

The data wins. The two `*RemoteExternal*` columns are evidently the documented ones renamed and
keep their meaning; `prof_other_rso` simply does not exist; and `compilation_time` is undocumented
and was byte-identical to `duration_compiling` in all 200,000 rows sampled before loading, so treat
it as a duplicate until something proves otherwise. Column names here are snake_case —
`persistentReadBytesS3` becomes `persistent_read_bytes_s3`.

## Two more places the data disagrees with itself

**0.65% of queries end before they start.** `created_time` is stamped by the control plane and
`end_time` by the workers, so clock skew makes 452,042 of the 69 million appear to finish tens to
hundreds of milliseconds before they began. `duration_total` is the authoritative duration —
computing `end_time - created_time` instead will hand you negative durations for one query in
150, which is exactly often enough to skew an average and rarely enough to go unnoticed.

**`scan_files` is not the same as `scan_assigned_files`**, though `schema.md` says it is. They
differ in 8.25% of rows. Treat them as two columns.

Both are in the published CSV at the same rates, so they are the dataset's, not this loader's.

`database_id` is the one nullable column: Snowflake writes `\N` where a query is not associated
with a database, and that is loaded as `NULL` rather than 0 — otherwise database 0 would look like
the most popular database in the dataset.

## Loading

```
lib/run.sh snowset populate --local
```

Two gzipped CSVs, 10 GB together, fetched once to disk and read from there rather than streamed
over HTTP on every retry — the host is one researcher's page at cs.cornell.edu and deserves to be
touched once. (Note the published links are `http://` and 301 to `https://`; a download without
`-L` silently produces a 169-byte redirect page.)
