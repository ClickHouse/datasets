# SFPD incidents — San Francisco police reports, 2003 to now

Police incident reports of the City and County of San Francisco, 2003 to now: what was reported, where,
when, and how it was resolved. The same shape as [`nypd_complaints`](../nypd_complaints/), and the
counterpart to it on the other coast.

The city replaced the dataset in May 2018 with a new schema and still publishes both halves, so the two
are stitched together here onto one set of columns; `era` says which one a row came from. The historical
half has no neighbourhood or subcategory, and those come out empty.

- Source: https://data.sfgov.org/ — `wg3w-h783` (2018 onwards) and `tmnf-yvry` (2003 to 2018)
- Updates: daily, reloading both halves — the city revises reports after the fact
- License: public domain (San Francisco open data)
- Asked for in [ClickHouse#50055](https://github.com/ClickHouse/ClickHouse/issues/50055), which names
  `wg3w-h783` only; the fifteen years before 2018 are here as well

## Tables

| Table | Rows | Description |
|---|---|---|
| `sfpd_incidents` | ~3 M | one report: `time`, `category`/`subcategory`/`description`, `resolution`, `police_district`, `neighborhood`, position |

`mercator_x` and `mercator_y` are materialized with minmax indices. Reports without a location have
`lat`/`lon` of zero rather than a false position.

## Attach

```sql
-- the whole collection (see the top-level README for the disk configuration)
ATTACH DATABASE datasets UUID 'e053c139-f7b8-4c82-acb7-6b259c5b19e8' ENGINE = Atomic
SETTINGS disk = 'datasets', lazy_load_tables = true;
```

or a single table with `./attach.sh table sfpd_incidents`.

## Example queries

See [`queries/`](queries/).
