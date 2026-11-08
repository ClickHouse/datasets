# Star Schema Benchmark — a star-schema variant of TPC-H at scale factor 100

A star-schema variant of TPC-H (O'Neil et al., 2009): one large fact table `lineorder` (600 M rows at SF 100)
surrounded by four small dimensions, and 13 queries in four flights. The denormalized `ssb_lineorder_flat`
table (all dimensions joined into the fact table) shows the typical ClickHouse way of avoiding joins.

- Source: generated with https://github.com/vadimtk/ssb-dbgen (`dbgen -s 100`); raw files mirrored at `raw/ssb/sf100/`
- Paper: https://www.cs.umb.edu/~poneil/StarSchemaB.pdf
- Updates: none

## Tables

| Table | Rows | Description |
|---|---|---|
| `ssb_lineorder` | 600 M | Fact table |
| `ssb_lineorder_flat` | 600 M | Fact table joined with all dimensions |
| `ssb_customer` | 3 M | Customer dimension |
| `ssb_part` | 1.4 M | Part dimension |
| `ssb_supplier` | 200 k | Supplier dimension |
| `ssb_date` | 2556 | Date dimension |

## Queries

The 13 queries are in [`queries/`](queries/), each file with the star-join form and the flat-table form.
