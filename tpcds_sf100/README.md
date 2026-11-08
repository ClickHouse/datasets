# TPC-DS, scale factor 100 — the decision-support benchmark: 24 tables, 99 queries

The decision-support benchmark with a complex snowflake schema (24 tables) and 99 reporting and ad-hoc
queries, with skewed data distributions. Columns that the specification does not mark NOT NULL are
Nullable, since the generated data contains NULLs.

- Source: generated with `dsdgen` (https://github.com/gregrahn/tpcds-kit) at scale factor 100; raw files mirrored at `raw/tpcds_sf100/`
- Specification: https://www.tpc.org/tpcds/
- Updates: none
- Other scale factors: [`tpcds_sf1`](tpcds_sf1/), [`tpcds_sf10`](tpcds_sf10/)

## Tables

24 tables prefixed `tpcds_sf100_`: the fact tables `tpcds_sf100_store_sales` (287,997,024 rows),
`tpcds_sf100_catalog_sales` (143,997,065), `tpcds_sf100_web_sales` (72,001,237),
`tpcds_sf100_store_returns`, `tpcds_sf100_catalog_returns`, `tpcds_sf100_web_returns`, `tpcds_sf100_inventory` (399,330,000)
and the dimensions (`tpcds_sf100_customer`, `tpcds_sf100_item`, `tpcds_sf100_date_dim`, `tpcds_sf100_store`, ...).

## Queries

The 99 queries are in [`queries/`](queries/) with table names prefixed `tpcds_sf100_`. Run them with the settings
from the ClickHouse repository for SQL-standard results:

```sql
SET join_use_nulls = 1, group_by_use_nulls = 1, union_default_mode = 'DISTINCT', intersect_default_mode = 'DISTINCT', joined_subquery_requires_alias = 0;
```
