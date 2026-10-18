# GeoNames — 13.5 million named places on Earth

Every country, populated place, mountain, stream, school and administrative division anyone has
registered, with coordinates — the gazetteer geocoders are built on. Plus 19.2 million alternate
names in every language.

- Source: [download.geonames.org](https://download.geonames.org/export/dump/) — eight files,
  600 MB compressed, no credentials and no rate limit
- Coverage: global, rebuilt daily upstream
- Updates: weekly, a full replace — see *A full snapshot every time*
- License: [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)

## Tables

| Table | Rows | Description |
|---|---|---|
| `geonames_alternate_names` | 19,231,038 | what else each place is called, by language |
| `geonames` | 13,474,691 | the gazetteer: one named place, with coordinates |
| `geonames_hierarchy` | 506,325 | which place contains which |
| `geonames_admin_divisions` | 51,506 | names of first- and second-order divisions |
| `geonames_feature_codes` | 684 | what each feature class and code means |
| `geonames_countries` | 252 | codes, capital, area, currency, languages, neighbours |

## Population is 0 for 96% of places, and that means "not recorded"

It is never empty in the source — GeoNames writes `0` — so `avg(population)` over a country comes
out near zero, `WHERE population < 1000` returns thirteen million rows, and "the smallest towns"
are the ones nobody has counted. Only 487,598 populated places out of 5.2 million carry a figure.

Every query that means it filters `population > 0`. The monitor asserts the proportion stays in
the range it is today, so that if GeoNames ever started filling the column in, the change would
be visible rather than silently altering what every existing query means.

## The admin codes are not keys on their own

`admin1_code` is `'06'`; `admin2_code` is `'101'`. They are unique only inside their parent, and
`geonames_admin_divisions` is keyed by the composite the source itself uses — `'AD.06'`,
`'AE.01.101'`. So the join has to rebuild the string:

```sql
SELECT g.name, a1.name AS region, a2.name AS district
FROM datasets.geonames AS g
LEFT JOIN datasets.geonames_admin_divisions AS a1
       ON a1.level = 1 AND a1.code = concat(g.country_code, '.', g.admin1_code)
LEFT JOIN datasets.geonames_admin_divisions AS a2
       ON a2.level = 2 AND a2.code = concat(g.country_code, '.', g.admin1_code, '.', g.admin2_code)
WHERE g.geonameid = 2643743;
```

Joining on `admin1_code` alone matches every country's division 06 simultaneously.

## One in ten "alternate names" is not a name

`isolanguage` is documented as a language code and mostly is, but GeoNames overloads the column:

| value | rows | what it actually is |
|---|---|---|
| *(empty)* | 7,342,874 | an unlabelled name — still a name |
| `wkdt` | 1,114,871 | a Wikidata id, `Q649` |
| `link` | 720,718 | a URL, usually Wikipedia |
| `post` | | a postal code |
| `iata`, `icao`, `faac` | | airport codes |
| `abbr` | | an abbreviation |
| `fr_1793` | | the name under the French Republican administration |

A search index built from this table without filtering offers `Q649` and
`https://en.wikipedia.org/wiki/Moscow` as things Moscow is called. Filter positively on the
languages you want, or at least exclude `('wkdt', 'link', 'post')`.
[`queries/03`](queries/03_what_a_place_is_called.sql) shows the mix for one city.

## `elevation` is surveyed and usually absent; `dem` is modelled and always there

`elevation` is a surveyed figure, present for about 5% of places, so it is `Nullable`. `dem` is
sampled from a terrain model for everything and uses **-9999** for sea or no data — which is a
value, and will come back as the deepest place on Earth from a naive `min(dem)`.

## Loading

```
geonames/populate/run.sh      # ~6 minutes
```

Every table is replaced whole, through a staging table, and the swap only happens if the new
version is not short. Each table's row count matches its source file exactly: 13,474,691 places,
19,231,038 alternate names, 506,325 hierarchy edges.

### A full snapshot every time

GeoNames rebuilds the dump daily and also publishes daily modification and deletion deltas. The
deltas are **not** used: applying a deletion needs a mutation, which a `plain_rewritable` disk
does not support, so a table built from deltas would accumulate every place ever registered and
drift from the source with nothing able to detect it. A full replace cannot drift. It runs weekly
rather than daily because a global gazetteer does not change fast enough to justify rewriting 33
million rows every morning.

### Two file-format quirks

`countryInfo.txt` is the only file with DOS line endings — all 252 lines — which ClickHouse's TSV
reader rejects outright, and it opens with a block of `#` comment lines that nothing in the
reader skips. Both are stripped before loading.

Everything is read as `TabSeparatedRaw`. The source documents these as plain tab-delimited UTF-8
with no escaping, and 25 rows of `allCountries` carry a literal backslash in a place name
(`Oliphant \ Ont`); `TabSeparated` would treat it as an escape introducer.

## See also

- [`world_bank_wdi`](../world_bank_wdi/) — joins on `geonames_countries.iso3`;
  [`queries/06`](queries/06_gazetteer_meets_the_macro_panel.sql) does exactly that
- [`overture`](../overture/), [`osm`](../osm/), [`foursquare_places`](../foursquare_places/) —
  the other geographies here: buildings, raw OSM nodes, and POIs
- [`kontur_population`](../kontur_population/) — population as a grid, where this is per place
