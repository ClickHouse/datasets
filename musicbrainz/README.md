# MusicBrainz — the open music encyclopaedia: artists, releases, pressings and tracks

The open music encyclopaedia: artists, the releases they issued, the individual pressings of those
releases, the tracks on each disc, the recordings those tracks point at, and the works those recordings
perform. Plus labels, areas, aliases, tags and the relationships that connect them — who was in which
band, who recorded whose composition, and when.

It is the reference dataset for music metadata. The core data is CC0, and MusicBrainz publishes the
whole database twice a week rather than making you scrape it.

- Source: https://data.metabrainz.org/pub/musicbrainz/data/fullexport/ (PostgreSQL COPY output, one TSV per table)
- Documentation: https://musicbrainz.org/doc/MusicBrainz_Database/Schema
- Updates: weekly, when a newer export appears
- License: the core data is [CC0](https://musicbrainz.org/doc/About/Data_License); some supplementary
  tables are CC BY-NC-SA. Only core tables are loaded here.

## Tables

38 tables, named `musicbrainz_<table>` after their upstream names. The ones you start from:

| Table | Rows | Description |
|---|---|---|
| `musicbrainz_artist` | ~3.0 M | a person, group, orchestra or character |
| `musicbrainz_artist_credit` / `_credit_name` | ~3.9 M / ~7.2 M | a credit line as printed, and each artist's part of it with its join phrase |
| `musicbrainz_release_group` | ~4.5 M | the album itself, above its individual pressings |
| `musicbrainz_release` | ~5.8 M | one issue of a release group: this pressing, this country, this barcode |
| `musicbrainz_medium` | ~6.3 M | one disc of a release |
| `musicbrainz_track` | ~50 M | one track on one medium |
| `musicbrainz_recording` | ~40 M | a distinct recorded performance, which many tracks may point at |
| `musicbrainz_work` | ~2.8 M | the composition, as distinct from any recording of it |
| `musicbrainz_label` | ~350 k | a label, imprint, publisher or pressing plant |
| `musicbrainz_area` | ~120 k | a country, subdivision, city or district |
| `musicbrainz_tag` + `_artist_tag`/`_label_tag`/`_recording_tag`/`_release_group_tag` | ~244 k + ~13 M | free-text tags and their vote counts |
| `musicbrainz_link` / `_link_type` / `musicbrainz_l_*` | ~1.1 M / ~700 / ~8.7 M | the relationship model |

and the lookup tables the columns point at: `artist_type`, `gender`, `label_type`, `language`,
`medium_format`, `release_status`, `release_packaging`, `release_group_primary_type`,
`release_group_secondary_type`, `script`, `work_type`, `area_type`.

## The shape of it

Four levels, which is the thing to understand before writing a query:

- a **work** is the composition — "Yesterday", the score;
- a **recording** is one performance of it, and many tracks can point at the same recording;
- a **release group** is the album as a concept;
- a **release** is one issue of that album — this pressing, in this country, with this barcode — which
  has **media** (discs), which have **tracks**.

Artists are not attached to releases directly but through an **artist credit**, which is the credit
line as printed. That is why `artist_credit_name` exists and carries a `join_phrase`: "Simon & Garfunkel"
and "Paul Simon feat. Art Garfunkel" are different credits over the same two artists.

Relationships all go through one generic model: an `l_<a>_<b>` row joins two entities and points at a
`link`, which points at a `link_type` naming what the relationship means and carrying the dates it held.
[`queries/09_band_membership.sql`](queries/09_band_membership.sql) walks it.

Dates are three nullable columns (`date_year`, `date_month`, `date_day`) rather than a date, because
MusicBrainz records exactly the precision the source had. NULLs are real throughout — the export keeps
`\N` where PostgreSQL had NULL, and the tables are `Nullable` wherever upstream is.

## Loading it

`populate/run.sh` takes the newest full export: 7.5 GB compressed for the core tables and 0.5 GB for
the derived ones, decompressed through `lbzip2` across all cores, then streamed table by table.
`MUSICBRAINZ_EXPORT=20260905-002519` pins a particular one. The archives are not mirrored into the
bucket's `raw/` prefix the way most sources here are: a new export appears twice a week, so a copy of
each would add 8 GB every few days to preserve something upstream has already superseded.

Each table's TSV is checked against the table's column count before it is loaded — a column added
upstream would otherwise load silently and shift every value after it. The table definitions are
generated from MusicBrainz's own `CreateTables.sql` by
[`generate-tables.py`](generate-tables.py); run it again after a schema change and read the diff.

The weekly update reloads in full rather than applying MusicBrainz's hourly replication packets, which
are PostgreSQL statements meant for a live schema. Each table goes through a staging table, so readers
keep the previous data until the new one is complete.

## Attach

```sql
-- the whole collection (see the top-level README for the disk configuration)
ATTACH DATABASE datasets UUID 'e053c139-f7b8-4c82-acb7-6b259c5b19e8' ENGINE = Atomic
SETTINGS disk = 'datasets', lazy_load_tables = true;
```

or a single table with `./attach.sh table musicbrainz_artist`.

## Example queries

See [`queries/`](queries/).
