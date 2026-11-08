# TPC-H, scale factor 100 — the classic decision-support benchmark, 8 tables and 22 queries

The classic decision-support benchmark: a wholesale supplier's data warehouse in third normal form
(8 tables, 600,037,902 `lineitem` rows at scale factor 100) and 22 analytical queries with lots of joins.
Table definitions follow the ClickHouse repository (`tests/benchmarks/tpc-h/init.sql`): identifiers are
UInt32, decimals `Decimal(12,2)`, fixed text `FixedString(N)`.

- Source: generated with `dbgen` (https://github.com/gregrahn/tpch-kit), files at https://clickhouse-datasets.s3.amazonaws.com/h/100/
- Specification: https://www.tpc.org/tpch/
- Updates: none
- Other scale factors: [`tpch_sf1`](tpch_sf1/), [`tpch_sf10`](tpch_sf10/)

## Tables

| Table | Rows |
|---|---|
| `tpch_sf100_nation` | 25 |
| `tpch_sf100_region` | 5 |
| `tpch_sf100_part` | 20,000,000 |
| `tpch_sf100_supplier` | 1,000,000 |
| `tpch_sf100_partsupp` | 80,000,000 |
| `tpch_sf100_customer` | 15,000,000 |
| `tpch_sf100_orders` | 150,000,000 |
| `tpch_sf100_lineitem` | 600,037,902 |

## Queries

The 22 queries are in [`queries/`](queries/) with table names prefixed `tpch_sf100_`. For SQL-standard semantics
run them with `SET join_use_nulls = 1`. Results agree with the official answers up to precision differences
permitted by the specification.
