# Anonymized web analytics — the Yandex.Metrica hits and visits used in ClickHouse benchmarks

Anonymized web analytics data used in ClickHouse tests and benchmarks: page hits (`hits`) and
visits/sessions (`visits`) of a set of websites from one week in March 2014, plus the obfuscated
100-million-row hits table that ClickBench is based on, and the table that ClickBench uses today.

- Source: https://datasets.clickhouse.com/hits/tsv/ and https://datasets.clickhouse.com/visits/tsv/;
  `metrica_hits_compatible` from the [ClickBench](https://github.com/ClickHouse/ClickBench#data-loading) files, https://datasets.clickhouse.com/hits_compatible/
- Updates: none

## Tables

| Table | Rows | Description |
|---|---|---|
| `metrica_hits` | 8.87 M | Page views (hits_v1), 133 columns |
| `metrica_visits` | 1.68 M | Sessions (visits_v1), CollapsingMergeTree with `Sign` (sum `Sign` to count visits) |
| `metrica_hits_100m` | 100 M | Obfuscated hits (hits_100m_obfuscated), 105 columns |
| `metrica_hits_compatible` | 100 M | The current `hits` table of ClickBench: 99,997,497 rows, 105 columns, with its schema and sorting key |

`metrica_hits_compatible` holds the same kind of data as `metrica_hits_100m`, in types that every database has: signed
integers instead of unsigned ones, and `String` instead of `FixedString`. `Refresh` is named `IsRefresh`, as in
ClickBench. To run the ClickBench queries, replace `hits` with `metrica_hits_compatible`.

## Example queries

See [`queries/`](queries/). More queries: the ClickHouse [stateful tests](https://github.com/ClickHouse/ClickHouse/tree/master/tests/queries/1_stateful)
and [ClickBench](https://github.com/ClickHouse/ClickBench).
