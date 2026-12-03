# Movebank animal tracking — where individual animals actually went

Where individual animals actually went. Every published data package of the
[Movebank Data Repository](https://datarepository.movebank.org/) — 436 of them, each with a DOI and an
open license — holding the GPS and satellite fixes of tagged birds, mammals, fish and insects, minute by
minute for as long as the tag kept reporting.

This is the trajectory counterpart to [`birds`](../birds/): eBird records that somebody saw a bird
somewhere, this records one bird's whole journey.

- Source: https://datarepository.movebank.org/ (DSpace REST API, no account needed for these packages;
  the wider Movebank API requires one and is not used here)
- Updates: monthly, adding newly deposited packages — a published package does not change
- License: per package, recorded in `movebank_studies.license`; the repository publishes them CC0 or CC BY

## Tables

| Table | Rows | Description |
|---|---|---|
| `movebank_events` | ~33 M | one location fix: `study_id`, `taxon`, `individual`, `tag`, `sensor`, `time`, `lon`/`lat` |
| `movebank_studies` | 410 | one package: title, DOI, license, authors, subjects, publication date, the files it came from and how many events were loaded |

`mercator_x` and `mercator_y` are materialized with minmax indices, and the events are ordered by
`(study_id, individual, time)` — one animal's track is a contiguous range.

Only the core Movebank columns are loaded. Every study adds its own sensor columns on top — ground
speed, height above ellipsoid, accelerometer bursts — and no two agree on them, so the loader takes the
set that is always present and reads it by name from each file's own header.

## Attach

```sql
-- the whole collection (see the top-level README for the disk configuration)
ATTACH DATABASE datasets UUID 'e053c139-f7b8-4c82-acb7-6b259c5b19e8' ENGINE = Atomic
SETTINGS disk = 'datasets', lazy_load_tables = true;
```

or a single table with `./attach.sh table movebank movebank_events`.

## Example queries

See [`queries/`](queries/).
