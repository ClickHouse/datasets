# TPC-H (scale factor 100)

The classic decision-support benchmark: a wholesale supplier's data warehouse in third normal form
(8 tables, 600 million `lineitem` rows at SF 100) and 22 analytical queries with lots of joins.
Table definitions follow the ClickHouse repository (`tests/benchmarks/tpc-h/init.sql`): identifiers are
UInt32, decimals `Decimal(12,2)`, fixed text `FixedString(N)`.

- Source: generated with `dbgen` (https://github.com/gregrahn/tpch-kit), files at https://clickhouse-datasets.s3.amazonaws.com/h/100/
- Specification: https://www.tpc.org/tpch/
- Updates: none

## Tables

`tpch_nation` (25), `tpch_region` (5), `tpch_part` (20 M), `tpch_supplier` (1 M), `tpch_partsupp` (80 M),
`tpch_customer` (15 M), `tpch_orders` (150 M), `tpch_lineitem` (600 M).

## Queries

The 22 queries are in [`queries/`](queries/) with table names prefixed `tpch_`. For SQL-standard semantics
run them with `SET join_use_nulls = 1`. Results agree with the official answers up to precision differences
permitted by the specification.
