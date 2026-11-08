# Discogs — every pressing of every record, catalogued by the people who own them

The collectors' database: every pressing of every record, as catalogued by the people who own them.
Catalogue numbers, matrix and runout etchings, pressing plants, country, format, the exact tracklist —
the detail that tells two pressings of the same album apart, which is Discogs' whole reason for
existing and is not in any other open dataset.

- Source: https://data.discogs.com/ (monthly XML dumps, published on the first of the month)
- Updates: monthly, on the third
- License: [CC0](https://creativecommons.org/about/cc0)

## Tables

| Table | Rows | Description |
|---|---|---|
| `discogs_releases` | ~19.4 M | one issue: `title`, `country`, `released`, `labels` with catalogue numbers, `formats`, `genres`/`styles`, `identifiers` (barcodes and runouts), `companies` (who pressed and mastered it), `artists` and `extraartists` |
| `discogs_tracks` | ~173 M | one track: `position` as printed, `title`, `duration` and `duration_seconds`, and any track-level artists |
| `discogs_artists` | ~10.2 M | a person or group, with `aliases`, `groups`, `members` and `namevariations` |
| `discogs_masters` | ~2.6 M | the album above its pressings, with the pressing Discogs treats as canonical |
| `discogs_labels` | ~2.4 M | a label, imprint or pressing plant, with its sublabels and parent |

A release points at a master through `master_id` (0 when it has none); a track points at a release
through `release_id`. Artists are embedded in each release as arrays rather than joined through a
credit table, which is how the dumps are shaped.

## Notes

- `released` is entered by hand and arrives in every partial form — `1999`, `1999-03`, `1999-03-00`.
  `released_date` is materialized from it, defaulting the missing components to 1 and NULL when there
  is no usable year. 2.6 M of the 19 M releases carry no date at all, and of the 16.8 M that do, 363
  are unparseable — a year of `0000`, or text. The dates run back further than you might expect: 331
  releases predate 1900 and the earliest is 1860-04-09, Scott's phonautogram of *Au Clair de la Lune*.
- `status` is `Accepted`, `Draft` or `Deleted`; `data_quality` is the editors' own confidence in the
  entry, and is worth filtering on for anything careful.
- The coverage is a collector's coverage. Vinyl and CD are catalogued in far more depth than streaming
  releases, so a curve over time says as much about what collectors bother to enter as about what was
  released. See [`queries/01_formats_over_time.sql`](queries/01_formats_over_time.sql).
- Genres and styles are a two-level taxonomy of Discogs' own: a dozen genres, several hundred styles
  beneath them.

## Loading it

The four dumps are one XML document each and `releases.xml` is over 100 GB uncompressed, so
`populate/run.sh` streams: gzip straight into a parser that yields one element at a time, straight into
the writer, never landing on disk. Tracklists come out of the same pass over the releases and go to
their own file and table, since there are ten times as many of them.

`DISCOGS_DUMP=20260901` pins a particular month; the default is the newest the index offers. Nothing is
mirrored into the bucket's `raw/` prefix — Discogs keeps every monthly dump back to 2008, so a second
copy would buy nothing.

The bucket the dumps used to be served from stopped answering in 2026 — `data.discogs.com` is the way
in now, and it takes the object key as a query parameter rather than a path.

## Attach

```sql
-- the whole collection (see the top-level README for the disk configuration)
ATTACH DATABASE datasets UUID 'e053c139-f7b8-4c82-acb7-6b259c5b19e8' ENGINE = Atomic
SETTINGS disk = 'datasets', lazy_load_tables = true;
```

or a single table with `./attach.sh table discogs_releases`.

## Example queries

See [`queries/`](queries/).
