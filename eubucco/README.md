# eubucco — 200 million European buildings, with height, age and use

Fifty national and regional cadastres plus OpenStreetMap, harmonised by TU Berlin and PIK into
a single schema covering 26 EU countries and Switzerland — 378 regions, 40,829 cities. It is
the only pan-European building database that carries **attributes** rather than just outlines,
which is what makes it worth having beside `microsoft_buildings` and `overture`.

- Source: the [Source Cooperative mirror](https://source.coop/abry-tudelft/eubucco) of
  [EUBUCCO v0.1](https://eubucco.com/) ([paper](https://www.nature.com/articles/s41597-023-02040-2))
- License: **ODbL** — inherited from OpenStreetMap, so share-alike
- Size: 106 GB of GeoParquet, 27 country files

## Tables

| Table | Rows | Description |
|---|---|---|
| `eubucco` | 198,263,912 | one building: outline, height, construction year, use, country |

## The attributes are patchy by country, not by accident

A building has a height, an age or a type **where the cadastre it came from recorded one**. The
Netherlands has a construction year for every one of its 9.7 million buildings; Cyprus and
Luxembourg have none at all. Across the whole set the authors report 73% with height, 24% with
age and 46% with type.

So **any average over a column here is an average over the countries that happen to record
it**, which is rarely the question anyone means to ask. `queries/01` prints the coverage per
country and should be the first thing you run.

## Malta is missing

The source describes itself as the EU-27 plus Switzerland. What it ships is 26 member states
plus Switzerland — there is no `MLT` file. The monitor asserts exactly 27 countries so a
release that adds Malta, or loses a country, is noticed rather than quietly changing what
"Europe" means in this table.

## Italy cost the whole dataset a decode step, over one building in twenty thousand

Italy's file mixes Polygon and MultiPolygon in one `geometry` column. GeoParquet types that as
the catch-all `Geometry`, and ClickHouse reads it as neither — declaring `Polygon` fails on the
multipolygons, declaring `MultiPolygon` fails on the polygons, casting the variant fails, and
`accurateCastOrNull` refuses the type outright:

```
Code: 53. CAST AS Array can only be performed between same-dimensional array types
```

The reader materialises the whole column before any `WHERE` can exclude the offenders, so there
is no filtering the problem away. Of Italy's **20,674,153** buildings, **20,673,151 are polygons
and 1,002 are multipolygons** — one row in twenty thousand, and it made the other twenty million
unreadable.

So no country's geometry is read as a shape. Every file is read as raw **WKB bytes**, which
always works because bytes are bytes, and each row is decoded individually: the type code in
the header is 3 for a polygon and 6 for a multipolygon, and `readWKBPolygon` /
`readWKBMultiPolygon` turn it into a shape. A polygon becomes a one-part multipolygon so that
every row has the same type. All 27 countries now load, Italy included and complete.

One wrinkle worth knowing if you write something similar: `if()` is **not** short-circuit. Both
branches are evaluated for every row, so the multipolygon reader sees the polygons too and
stops the query. Each reader is therefore fed a trivially valid shape for the rows its branch
will discard — which is why the condition appears twice in the loader.

## `type` is harmonised; `type_source` is what the cadastre said

`type` is one of `residential`, `non-residential` or `unknown` and is comparable across
borders. `type_source` is the national class it was mapped from — `4_1_office`,
`2_agriculture`, `3_industrial` — which is finer but means different things in different
countries.

## Construction years include obvious nonsense

The source calls the column `age` and stores a year. The Dutch cadastre alone offers buildings
built in year 5. Values are kept as published — filtering them is an analysis decision, not a
loading one — so put a plausible range in the `WHERE` before averaging, as `queries/02` does.

## Loading

```
eubucco/populate/run.sh                   # about an hour
EUBUCCO_ONLY=NLD,ESP eubucco/populate/run.sh
```

Countries are attempted smallest first, so a run produces usable data within a minute rather
than after Germany's 47 GB file, and a country already in the table is skipped.

**The structure is declared, and here that is not optional.** `type` is a string in every file
that has values and all-NULL in the files that do not, so inference reads it as `Float64` in
Cyprus, Luxembourg and the Netherlands and as `String` elsewhere. Loading country by country
with inference would give a different schema per country and silently drop `type` wherever it
guessed a number.

Area is Cartesian, scaled by the length of a degree of longitude at that latitude — the same
approximation [`microsoft_buildings`](../microsoft_buildings/) uses, accurate at the size of a
building to far better than the tracing error, and it avoids reprojecting 200 million polygons
to measure them.

## See also

- [`microsoft_buildings`](../microsoft_buildings/) — 1.4 billion footprints worldwide, no attributes
- [`usa_structures`](../usa_structures/) — the American equivalent, with occupancy and elevation
- [`overture`](../overture/) — buildings among much else, globally
