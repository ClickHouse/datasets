# ZIP Code Tabulation Areas — the Census Bureau's map of American ZIP Codes

The boundary of every ZCTA, in every vintage the Census Bureau has published a national file
for: 2012 to now, about 33,000 areas each, as real `MultiPolygon` geometry you can run
`pointInPolygon` against.

- Source: [TIGER/Line shapefiles](https://www2.census.gov/geo/tiger/) from the US Census Bureau
- Coverage: **2012 to the current vintage**, the fifty states, DC and Puerto Rico
- Updates: one vintage a year, usually in the autumn
- License: **public domain**, as a work of the US government

## Tables

| Table | Description |
|---|---|
| `zcta` | one area in one vintage: code, land and water area, an internal point, the boundary |
| `zcta_files` | the loader's ledger, one row a vintage |

## A ZCTA is not a ZIP Code

This is the thing to understand before using it, and it is not a detail.

A **ZIP Code** is a set of delivery routes. It is a property of an address, not an area —
which is why a ZIP Code can be a single office building, or a single PO box counter, or a
line of postboxes along a highway. The Postal Service does not publish ZIP Codes as polygons
except as a paid product, [USPS ZIP Code Boundaries](https://postalpro.usps.com/zcb), whose
license forbids distributing the data, publishing any compilation of it, or building a
database from it — so it cannot be in a collection like this one.

A **ZCTA** is built the other way round. The Census Bureau takes census blocks and assigns
each to whichever ZIP Code most of the addresses in it use, then dissolves the blocks into
an area. So:

- it is an approximation, and it is coarsest exactly where blocks are large and ZIP Codes
  small, which is rural areas;
- it lags the Postal Service, which moves ZIP Code boundaries continuously;
- a ZIP Code with no residential addresses — PO-box-only codes, and the ones assigned to a
  single large recipient — has no ZCTA at all;
- ZCTAs do not overlap, but they do not cover the country either: since 2010, large water bodies
  and big unpopulated tracts belong to none. The 2026 vintage has 7.32 million km² of land, about
  four fifths of the United States and Puerto Rico, so a point in a desert or a national forest
  may match nothing.

For joining data to geography, this is what nearly everyone uses, and it is the right tool.
For deciding what a parcel costs, or which carrier walks a street, it is the wrong one.

## Two definitions, and the seam between them

`vintage` is the TIGER/Line year, and it spans a redefinition:

| vintage | ZCTAs from | column in the shapefile |
|---|---|---|
| 2012–2019 | the 2010 census | `ZCTA5CE10` |
| 2020–now | the 2020 census | `ZCTA5CE20` |

They were redrawn in between. A boundary that changes between 2019 and 2020 is almost
certainly the redefinition rather than anything that happened on the ground, and comparing
across that seam is comparing two different constructions. Within either range the changes
are real.

2010 and 2011 have a `ZCTA5` directory in TIGER but only per-state files, so the national
series starts at 2012.

## The geometry

`geom` is a `MultiPolygon`: several polygons where a ZCTA is split by water or wraps an
enclave, and inner rings where it has holes. The shapefile's ring orientation is what
distinguishes the two — an outer ring is clockwise, a hole is counter-clockwise — and the
loader groups them on that basis.

`lat`/`lon` are the Bureau's *internal point*, not the centroid. The distinction matters for
a C-shaped or ring-shaped area, where the centroid falls outside: an internal point is
guaranteed to be inside. The monitor checks exactly that, which is also the end-to-end test
that the rings were assembled the right way round.

## Drawing it

```bash
clickhouse client --database datasets --queries-file zcta/queries/06_heatmap.sql > heatmap.png
```

![the lower 48 states, every ZCTA coloured by its land area, the smallest brightest](images/heatmap.png)

Every ZCTA of the lower 48 states in the latest vintage, filled with a colour for its land area:
white at 3 km² and below, darkest red at 3,000 km² and above, on a logarithmic scale. There is no
population in this table, but ZIP Codes are small where addresses are dense, so the cities light
up. Black inside the country is land with no ZCTA, most of it in the West.

The query fills the polygons itself, by intersecting every boundary segment with the pixel rows,
and reads one vintage: 0.8 GB, in a few seconds.

## Loading it yourself

There is no `ogr2ogr` on the machine this was built on and `pip` is externally managed, so
`convert.py` reads the `.shp` and the `.dbf` directly. Both formats are simple — a header and
a run of records, and dBase III — and the reader is shorter than the argument for a
dependency. It emits a ClickHouse `MultiPolygon` literal, so the column is real geometry
rather than a string someone has to parse again.

One vintage is an 800 MB shapefile and 51 million points, and converts in about 45 seconds.

## See also

- [`uk_postcodes`](../uk_postcodes/) — the same idea for the United Kingdom, where the Royal
  Mail's own geography *is* published
- [`kontur_population`](../kontur_population/) — population on a hexagonal grid, which avoids
  the whole question of administrative boundaries
- [`overture`](../overture/) — building footprints, for when a ZCTA is too coarse
