# Redset — Amazon Redshift query metadata

Three months of real query metadata from the Amazon Redshift fleet: **441 million queries** across
200 provisioned and 200 serverless instances, sampled in 2024. Published by AWS alongside *Why TPC
Is Not Enough: An Analysis of the Amazon Redshift Fleet* (VLDB 2024).

There is no SQL text here. Every query is reduced to what it did — how long it compiled, queued and
ran, how much it scanned and spilled, how many joins and scans and aggregations were in its plan,
and which anonymised table ids it touched. That turns out to be enough to answer the question the
paper asks: whether the benchmarks everyone tunes against look anything like the work a warehouse
actually does. They don't.

- Source: <https://github.com/amazon-science/redset>
- Paper: [Why TPC Is Not Enough](https://www.vldb.org/pvldb/vol17/p3694-saxena.pdf) (PVLDB 17)
- Coverage: three months of 2024, 200 provisioned + 200 serverless instances
- Updates: none — a fixed published snapshot
- **License: [CC BY-NC 4.0](LICENSE-redset.txt) — non-commercial.** Redset © 2024 by Amazon. The
  full terms ship verbatim in this directory.

## Tables

| Table | Rows | Description |
|---|---|---|
| `redset_queries` | 441,352,193 | one query: timings, bytes scanned and spilled, plan shape, table ids touched |

433,107,811 provisioned and 8,244,382 serverless, told apart by the `source` column.

## It is a biased sample, deliberately

Instances were picked by a "busy-ness" score to give a diverse set of workloads each worth studying
on its own. Redset is **not** a representative sample of Redshift, and AWS says so. Any sentence of
the form "x% of Redshift queries…" derived from this table is wrong, however carefully the
percentage was computed.

What it is for is the opposite direction: pulling out one instance's three months and treating it
as a workload — for building a benchmark that behaves like something real, or for training a
forecaster. `instance_id` leads the sort key for exactly that reason.

## The interesting columns

`feature_fingerprint` is a hash of the query shape. Equal fingerprints mean the same query shape
ran again, which is how you measure repetition without ever seeing a query — and real workloads are
far more repetitive than benchmarks assume.

`read_table_ids` and `write_table_ids` arrive upstream as comma-separated strings and are stored
here as `Array(UInt64)`. That makes "which queries touched table 14908" a `has()` rather than a
substring match that would also match 149080.

`cluster_size` applies to provisioned instances only and is `NULL` for every serverless row — the
column does not mean "zero nodes", it means the question does not apply. The same goes for
`compile_duration_ms` on a query that was never compiled, and for the three
`num_*_tables_accessed` counts. Everything that could honestly be zero is zero.

## Loading

```
lib/run.sh redset populate --local
```

Both files are read straight out of Amazon's public bucket with `NOSIGN`; nothing is staged on
disk. The 17 GB provisioned file is loaded in instance-id ranges rather than one statement, so a
dropped connection two hours in costs a slice instead of the whole thing, and the insert never has
to hold 433 million rows of sort buffer at once.
