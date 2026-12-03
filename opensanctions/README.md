# opensanctions — sanctions, politically exposed persons and watchlists, merged

**License: CC BY-NC 4.0 — non-commercial use only.** OpenSanctions is free for journalists,
researchers and non-profits; any use inside a business, compliance screening included, needs a
license from [OpenSanctions](https://www.opensanctions.org/licensing/). This collection
redistributes the data unchanged under the same terms; the license text and OpenSanctions'
statement of it are in [LICENSE-opensanctions.txt](LICENSE-opensanctions.txt).

OpenSanctions' default collection: 3.9 million people, companies, vessels and crypto wallets from
about 500 sources — 86 official sanctions lists from 52 countries and bodies, registers of
politically exposed persons, wanted lists, debarment lists — merged into one deduplicated graph,
with every fact traceable to the source that asserted it.

- Source: [data.opensanctions.org](https://www.opensanctions.org/datasets/default/) —
  `statements.csv` (9.5 GB) and `entities.ftm.json` (2.6 GB) of the current version of the
  `default` collection, and the [catalogue](https://data.opensanctions.org/datasets/latest/index.json)
- License: CC BY-NC 4.0, "The data is licensed under the terms of Creative Commons 4.0
  Attribution NonCommercial" (opensanctions.org)
- Updates: daily rebuild from the newest version (OpenSanctions publishes several a day)

## Tables

| Table | Rows (2026-11-28) | Description |
|---|---|---|
| `opensanctions_statements` | 38,406,530 | one per entity, property, value and source dataset, with first and last seen |
| `opensanctions_entities` | 3,934,374 | one per merged entity, all properties as a `Map(String, Array(String))`; 1,254,209 targets |
| `opensanctions_datasets` | 515 | the catalogue: 471 sources, 14 collections, 30 enrichment sources |
| `opensanctions_builds` | per build | the version loaded, the counts its index states, the rows each table got |

1.6 GB compressed.

## Two shapes of the same data

`opensanctions_entities` is the convenient one: one row per entity, `properties['name']`,
`properties['birthDate']`, `properties['topics']`. `target` marks the subjects of a list
(sanctioned, wanted, politically exposed); the rest are the people and companies around them, and
the relationship entities — `Sanction` (who listed whom, when, under which programme),
`Ownership`, `Directorship`, `Family`, `Occupancy` (who held which public post).

`opensanctions_statements` is the provenance: the same values, one row per source that asserts
each one, with `first_seen` and `last_seen`. That is where to ask which list says what, and how
long it has said it.

```sql
SELECT dataset, prop, value, first_seen
FROM datasets.opensanctions_statements
WHERE canonical_id = (SELECT id FROM datasets.opensanctions_entities
                      WHERE caption = 'Sait-Salam Gutseriyev' LIMIT 1)
  AND prop IN ('topics', 'birthDate', 'nationality')
ORDER BY prop, dataset
```

Ids: `NK-...` is an OpenSanctions cluster of source records, `Q...` one matched to Wikidata,
anything else a single source's id. An entity-typed value (`prop_type = 'entity'`, or the
`entity`, `owner`, `asset`, `holder` properties) is the canonical id of another entity.

## Joins

- [gleif](../gleif/README.md): 10,824 entities carry a `leiCode`, every one of which is in
  `gleif_lei`; from there `gleif_relationships` gives the sanctioned company's subsidiaries
  ([queries/05](queries/05_sanctioned_groups_in_gleif.sql)).
- [icij_offshore_leaks](../icij_offshore_leaks/README.md): sanctioned people's names and aliases
  against the officers of offshore companies ([queries/06](queries/06_sanctioned_people_in_offshore_leaks.sql)).
  A name match is a lead, not an identification.

## How the load works

Each run reads `index.json` of the default collection, which names the version and lists the
exports of that version with their SHA-1 and size. When the version differs from the newest
build's, both exports are downloaded by their versioned URLs (never the moving `latest` aliases,
so the pair is consistent), checked against the SHA-1s, and loaded into staging tables. Nothing is
swapped in unless the entities number exactly the index's `entity_count`, the targets exactly its
`target_count`, and the statements describe exactly those entities; then all three tables are
replaced and the build is recorded. A replace cannot double-count.

`statements.csv` quotes every field and its values contain commas and newlines; it is read as CSV,
by position, after its header has been checked against the fourteen expected names.

**History.** OpenSanctions keeps dated archives of every version, but they are for licensed
customers (`data.opensanctions.org/datasets/<date>/...` answers 403). What history the public data
has is in the statements: `first_seen` is tracked since July 2021 (earlier dates, back to
2018-03-08, are carried over), and a statement that is no longer seen is dropped from the export,
so the table holds what is true now and since when, not what was once listed and removed. The
oldest `last_seen` in the 2026-11-28 export is 2026-08-10.

Left out: the `names.txt`, `senzing.json`, `targets.nested.json` and `targets.simple.csv` exports,
which are other shapes of the same entities.
