# Coffee shop benchmark — a synthetic retail star schema for the versions benchmark

A synthetic retail star schema: a sales fact table joined to a shop-location dimension and a versioned
product catalogue. It is the `coffeeshop` dataset of the
[ClickHouse versions benchmark](https://benchmark.clickhouse.com/versions/), whose queries are joins with
window functions over date ranges — a different shape from the single flat table of ClickBench.

- Source: `s3://clickhouse-datasets/coffeeshop/` (Iceberg tables, read with `icebergS3()`), the data behind
  https://github.com/ClickHouse/ClickBench/tree/main/versions
- Updates: none (static)

## Tables

| Table | Rows | Description |
|---|---|---|
| `coffeeshop_dim_locations` | 1 k | shop locations: city, state, country, region |
| `coffeeshop_dim_products` | 26 | product catalogue with cost and price, valid between `from_date` and `to_date` |
| `coffeeshop_fact_sales_500m` | 721 M | one row per order line: date, time of day, season, location, product, quantity, amount, discount (77 GiB) |
| `coffeeshop_fact_sales_1b` | 1.44 G | the same at twice the scale |
| `coffeeshop_fact_sales_5b` | 7.21 G | and at ten times |

The three fact tables are independent scales of the same schema, so a query written against one runs
against the others by changing the table name. The names count *orders*, not rows: an order has about
1.44 lines on average, so the `500m` table holds 721 M rows — 77 GiB, most of it the four identifier
columns. `populate` loads only that one by default;
`COFFEESHOP_SCALES=500m,1b,5b lib/run.sh coffeeshop populate` adds the other two.

The dimensions carry a `synth_date` column upstream, which only exists so that the benchmark can create
the tables on ClickHouse releases from 2013 that required a Date column in the engine definition. It
carries no information and is not loaded here.

## Attach

```sql
-- the whole collection (see the top-level README for the disk configuration)
ATTACH DATABASE datasets UUID 'e053c139-f7b8-4c82-acb7-6b259c5b19e8' ENGINE = Atomic
SETTINGS disk = 'datasets', lazy_load_tables = true;
```

or a single table with `./attach.sh table coffeeshop coffeeshop_fact_sales_500m`.

## Example queries

See [`queries/`](queries/).
