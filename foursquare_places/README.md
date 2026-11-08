# Foursquare Open Source Places — a global point-of-interest directory, openly licensed

Over 100 million points of interest (shops, restaurants, parks, playgrounds, monuments, ...) with names,
addresses, coordinates, categories, opening/closing dates and social media handles, from Foursquare's
open data release (Apache 2.0).

- Source: the [Source Cooperative mirror](https://source.coop/fused/fsq-os-places)
  (`s3://us-west-2.opendata.source.coop/fused/fsq-os-places/<release>/places/`)
- Release loaded: **2025-02-06**, the newest that exists
- Updates: none available — see below

## Foursquare withdrew the original data

This loaded from Foursquare's own bucket, `s3://fsq-os-places-us-east-1/release/dt=<date>/`,
until that bucket was emptied. It now contains exactly two objects, `LICENSE.txt` and
`NOTICE.txt`, and nothing else; the release listing the loader walked returns nothing, which is
why this dataset sat defined and unloaded.

The data here comes from the mirror on Source Cooperative, which holds four releases
(2024-11-19 through 2025-02-06) and is the only copy still openly served. The licence is
unchanged — Apache 2.0, as the withdrawn bucket's own `NOTICE.txt` still states.

The mirror carries the places table only; there is no `categories/` directory. Nothing is lost,
because every place row carries `fsq_category_ids` beside `fsq_category_labels` and a label is
the whole path through the taxonomy — `Business and Professional Services > Automotive Service >
Automotive Repair Shop`. `foursquare_categories` is rebuilt from those after the places land:
1,238 categories, ten at the top level, six deep, every ancestor id resolved by matching a
label prefix back to the category that owns it.
- Visualization: the "Places" layer of https://adsb.exposed/

## Tables

| Table | Rows | Description |
|---|---|---|
| `foursquare_places` | 100 M+ | One row per place; `category` (alias) is the first category label |
| `foursquare_categories` | 1.5 k | Category taxonomy |

## Example queries

See [`queries/`](queries/).
