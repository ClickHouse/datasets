# TPC-DS, scale factor 10 — the decision-support benchmark: 24 tables, 99 queries

The decision-support benchmark with a complex snowflake schema (24 tables) and 99 reporting and ad-hoc
queries, with skewed data distributions. Columns that the specification does not mark NOT NULL are
Nullable, since the generated data contains NULLs.

- Source: generated with `dsdgen` (https://github.com/gregrahn/tpcds-kit) at scale factor 10; raw files mirrored at `raw/tpcds_sf10/`
- Specification: https://www.tpc.org/tpcds/
- Updates: none
- Other scale factors: [`tpcds_sf1`](tpcds_sf1/), [`tpcds_sf100`](tpcds_sf100/)

## Tables

24 tables prefixed `tpcds_sf10_`: the fact tables `tpcds_sf10_store_sales` (28,800,991 rows),
`tpcds_sf10_catalog_sales` (14,401,261), `tpcds_sf10_web_sales` (7,197,566),
`tpcds_sf10_store_returns`, `tpcds_sf10_catalog_returns`, `tpcds_sf10_web_returns`, `tpcds_sf10_inventory` (133,110,000)
and the dimensions (`tpcds_sf10_customer`, `tpcds_sf10_item`, `tpcds_sf10_date_dim`, `tpcds_sf10_store`, ...).

## Queries

The 99 queries are in [`queries/`](queries/) with table names prefixed `tpcds_sf10_`. Run them with the settings
from the ClickHouse repository for SQL-standard results:

```sql
SET join_use_nulls = 1, group_by_use_nulls = 1, union_default_mode = 'DISTINCT', intersect_default_mode = 'DISTINCT', joined_subquery_requires_alias = 0;
```
