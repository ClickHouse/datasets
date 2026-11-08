# TPC-DS, scale factor 1 — the decision-support benchmark: 24 tables, 99 queries

The decision-support benchmark with a complex snowflake schema (24 tables) and 99 reporting and ad-hoc
queries, with skewed data distributions. Columns that the specification does not mark NOT NULL are
Nullable, since the generated data contains NULLs.

- Source: generated with `dsdgen` (https://github.com/gregrahn/tpcds-kit) at scale factor 1; raw files mirrored at `raw/tpcds_sf1/`
- Specification: https://www.tpc.org/tpcds/
- Updates: none
- Other scale factors: [`tpcds_sf10`](tpcds_sf10/), [`tpcds_sf100`](tpcds_sf100/)

## Tables

24 tables prefixed `tpcds_sf1_`: the fact tables `tpcds_sf1_store_sales` (2,880,404 rows),
`tpcds_sf1_catalog_sales` (1,441,548), `tpcds_sf1_web_sales` (719,384),
`tpcds_sf1_store_returns`, `tpcds_sf1_catalog_returns`, `tpcds_sf1_web_returns`, `tpcds_sf1_inventory` (11,745,000)
and the dimensions (`tpcds_sf1_customer`, `tpcds_sf1_item`, `tpcds_sf1_date_dim`, `tpcds_sf1_store`, ...).

## Queries

The 99 queries are in [`queries/`](queries/) with table names prefixed `tpcds_sf1_`. Run them with the settings
from the ClickHouse repository for SQL-standard results:

```sql
SET join_use_nulls = 1, group_by_use_nulls = 1, union_default_mode = 'DISTINCT', intersect_default_mode = 'DISTINCT', joined_subquery_requires_alias = 0;
```
