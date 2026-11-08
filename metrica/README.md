# Anonymized web analytics — the Yandex.Metrica hits and visits used in ClickHouse benchmarks

Anonymized web analytics data used in ClickHouse tests and benchmarks: page hits (`hits`) and
visits/sessions (`visits`) of a set of websites from one week in March 2014, plus the obfuscated
100-million-row hits table that ClickBench is based on.

- Source: https://datasets.clickhouse.com/hits/tsv/ and https://datasets.clickhouse.com/visits/tsv/
- Updates: none

## Tables

| Table | Rows | Description |
|---|---|---|
| `metrica_hits` | 8.87 M | Page views (hits_v1), 133 columns |
| `metrica_visits` | 1.68 M | Sessions (visits_v1), CollapsingMergeTree with `Sign` (sum `Sign` to count visits) |
| `metrica_hits_100m` | 100 M | Obfuscated hits (hits_100m_obfuscated), 105 columns |

## Example queries

See [`queries/`](queries/). More queries: the ClickHouse [stateful tests](https://github.com/ClickHouse/ClickHouse/tree/master/tests/queries/1_stateful)
and [ClickBench](https://github.com/ClickHouse/ClickBench).
