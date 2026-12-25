# Birds — 1.5 billion eBird sightings: what was seen, where, when and by whom

1.5 billion bird observations from [eBird](https://ebird.org/), the Cornell Lab of Ornithology's
citizen-science project: where and when someone saw a bird, which species it was, and who reported it.
This is the dataset behind the *Birds* layer of [adsb.exposed](https://adsb.exposed/?dataset=Birds), with
the same Web Mercator columns and Morton-ordered key, so a map tile is a short range scan.

- Source: the eBird Observation Dataset (EOD), GBIF dataset key `4fa7b334-ce0d-4e88-aaae-2e0c138d049e`,
  [doi:10.15468/aomfnb](https://doi.org/10.15468/aomfnb). Read from the GBIF Open Data snapshot on AWS
  (`s3://gbif-open-data-us-east-1/occurrence/<snapshot>/occurrence.parquet/`), filtered to that key.
  The Darwin Core archive eBird used to be distributed as, `hosted-datasets.gbif.org/eBird/…-dwca-1.0.zip`,
  is a 404 today even though GBIF's registry still advertises it; the AWS snapshot has the same records,
  needs no account, and is refreshed monthly.
- Common names come from the GBIF backbone taxonomy
  (`hosted-datasets.gbif.org/datasets/backbone/current/backbone.zip`, `VernacularName.tsv`).
- Updates: monthly rebuild when a new GBIF snapshot appears
- License: CC BY 4.0, © Cornell Lab of Ornithology

## Tables

| Table | Rows | Description |
|---|---|---|
| `birds` | 1.5 G | one observation: position, date, taxonomy, common name, observer, locality |
| `birds_sample10` | 150 M | random 10% sample, for interactive maps |
| `birds_vernacular_names` | 1.4 M | common names of every taxon in the GBIF backbone, in every language it has one |

`mercator_x` and `mercator_y` are materialized from `lat`/`lon`, and both tables are ordered by
`mortonEncode(mercator_x, mercator_y), date` with minmax indices on the two coordinates.
`vernacularname` is the English name resolved from `birds_vernacular_names` at load time; the other
languages stay in that table.

## How this relates to `gbif`

[`gbif`](../gbif/) is all of GBIF — 2.8 billion records of every kingdom of life — and eBird is the
largest dataset inside it, so these observations are a subset of `gbif_occurrences`. They are worth their
own table anyway: bird-specific, with common names attached, and small enough to query interactively.

## Attach

```sql
-- the whole collection (see the top-level README for the disk configuration)
ATTACH DATABASE datasets UUID 'e053c139-f7b8-4c82-acb7-6b259c5b19e8' ENGINE = Atomic
SETTINGS disk = 'datasets', lazy_load_tables = true;
```

or a single table with `./attach.sh table birds birds_sample10`.

## Drawing it

Every picture here is the result of one query with `FORMAT PNG`, and each takes a few seconds. There is no
map underneath: the coasts, the roads and the ship routes are only the places where people saw birds. The
colours follow [adsb.exposed](https://adsb.exposed/?dataset=Birds), where the same data is an interactive map.

```bash
clickhouse client --database datasets --queries-file birds/queries/07_every_sighting.sql    > world.png
clickhouse client --database datasets --queries-file birds/queries/08_which_birds_where.sql > kinds.png
clickhouse client --database datasets --queries-file birds/queries/09_two_crows.sql         > crows.png
clickhouse client --database datasets --queries-file birds/queries/10_open_sea.sql          > sea.png
clickhouse client --database datasets --queries-file birds/queries/11_migration.sql         > migration.png
```

![every bird sighting on Earth](images/world.png)

Every sighting in the table. In Alaska, the Amazon and the Australian outback the birds are reported along
the roads and the rivers, because that is where the people are.

![the world by the kind of bird reported more than elsewhere](images/kinds.png)

The kind of bird that is reported more often than in the rest of the world. Ducks and geese are blue, and
they fill the lakes of the North American prairie. Birds of prey are red, from Texas to Spain. Herons,
pelicans and cormorants are magenta in Florida and India. Parrots, hummingbirds and pigeons are yellow in
South America and Australia. Gulls and waders are cyan in the north, songbirds are green, and the birds of
the open sea are white.

![a year of migration in the Americas](images/migration.png)

A year of migration, one frame per week, with all the years put together. The Sandhill Crane is blue, the
Barn Swallow is orange, the Ruby-throated Hummingbird is green, and swallows with hummingbirds are yellow.
The brightness is the share of the sightings and not their number, so it shows the birds and not the people.

![the border between the Carrion Crow and the Hooded Crow](images/crows.png)

Two crows divide Europe: the Carrion Crow is blue, the Hooded Crow is orange, and the places with both are
white. The line between them runs through Scotland, Denmark, Germany, Czechia, Austria and the Alps.

![albatrosses, petrels, storm petrels and penguins](images/sea.png)

The birds of the open sea: albatrosses are yellow, petrels and shearwaters are magenta, storm petrels are
cyan, and penguins are green. People see them from ships, so the ship routes are visible, such as the fan
from Tierra del Fuego to Antarctica.

## Example queries

See [`queries/`](queries/).
