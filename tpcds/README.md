# TPC-DS (scale factor 100)

The decision-support benchmark with a complex snowflake schema (24 tables) and 99 reporting and ad-hoc
queries, with skewed data distributions. Columns that the specification does not mark NOT NULL are
Nullable, since the generated data contains NULLs.

- Source: generated with `dsdgen` (https://github.com/gregrahn/tpcds-kit), raw files mirrored at `raw/tpcds/sf100/`
- Specification: https://www.tpc.org/tpcds/
- Updates: none

## Tables

24 tables prefixed `tpcds_`: the fact tables `store_sales` (288 M), `catalog_sales` (144 M), `web_sales` (72 M),
`store_returns`, `catalog_returns`, `web_returns`, `inventory` (399 M) and the dimensions
(`customer`, `item`, `date_dim`, `store`, ...).

## Queries

The 99 queries are in [`queries/`](queries/) with table names prefixed `tpcds_`. Run them with the settings
from the ClickHouse repository for SQL-standard results:

```sql
SET join_use_nulls = 1, group_by_use_nulls = 1, union_default_mode = 'DISTINCT', intersect_default_mode = 'DISTINCT', joined_subquery_requires_alias = 0;
```
