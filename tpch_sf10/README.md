# TPC-H, scale factor 10 — the classic decision-support benchmark, 8 tables and 22 queries

The classic decision-support benchmark: a wholesale supplier's data warehouse in third normal form
(8 tables, 59,986,052 `lineitem` rows at scale factor 10) and 22 analytical queries with lots of joins.
Table definitions follow the ClickHouse repository (`tests/benchmarks/tpc-h/init.sql`): identifiers are
UInt32, decimals `Decimal(12,2)`, fixed text `FixedString(N)`.

- Source: generated with `dbgen` (https://github.com/gregrahn/tpch-kit), files at https://clickhouse-datasets.s3.amazonaws.com/h/10/
- Specification: https://www.tpc.org/tpch/
- Updates: none
- Other scale factors: [`tpch_sf1`](tpch_sf1/), [`tpch_sf100`](tpch_sf100/)

## Tables

| Table | Rows |
|---|---|
| `tpch_sf10_nation` | 25 |
| `tpch_sf10_region` | 5 |
| `tpch_sf10_part` | 2,000,000 |
| `tpch_sf10_supplier` | 100,000 |
| `tpch_sf10_partsupp` | 8,000,000 |
| `tpch_sf10_customer` | 1,500,000 |
| `tpch_sf10_orders` | 15,000,000 |
| `tpch_sf10_lineitem` | 59,986,052 |

## Queries

The 22 queries are in [`queries/`](queries/) with table names prefixed `tpch_sf10_`. For SQL-standard semantics
run them with `SET join_use_nulls = 1`. Results agree with the official answers up to precision differences
permitted by the specification.
