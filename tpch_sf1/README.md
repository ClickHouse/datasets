# TPC-H, scale factor 1 — the classic decision-support benchmark, 8 tables and 22 queries

The classic decision-support benchmark: a wholesale supplier's data warehouse in third normal form
(8 tables, 6,001,215 `lineitem` rows at scale factor 1) and 22 analytical queries with lots of joins.
Table definitions follow the ClickHouse repository (`tests/benchmarks/tpc-h/init.sql`): identifiers are
UInt32, decimals `Decimal(12,2)`, fixed text `FixedString(N)`.

- Source: generated with `dbgen` (https://github.com/gregrahn/tpch-kit), files at https://clickhouse-datasets.s3.amazonaws.com/h/1/
- Specification: https://www.tpc.org/tpch/
- Updates: none
- Other scale factors: [`tpch_sf10`](tpch_sf10/), [`tpch_sf100`](tpch_sf100/)

## Tables

| Table | Rows |
|---|---|
| `tpch_sf1_nation` | 25 |
| `tpch_sf1_region` | 5 |
| `tpch_sf1_part` | 200,000 |
| `tpch_sf1_supplier` | 10,000 |
| `tpch_sf1_partsupp` | 800,000 |
| `tpch_sf1_customer` | 150,000 |
| `tpch_sf1_orders` | 1,500,000 |
| `tpch_sf1_lineitem` | 6,001,215 |

## Queries

The 22 queries are in [`queries/`](queries/) with table names prefixed `tpch_sf1_`. For SQL-standard semantics
run them with `SET join_use_nulls = 1`. Results agree with the official answers up to precision differences
permitted by the specification.
