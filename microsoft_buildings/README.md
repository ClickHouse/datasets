# Microsoft building footprints — ~1.4 billion buildings, as polygons

Machine-extracted building outlines from satellite and aerial imagery, published by Microsoft's
Bing Maps team. This is the actual **footprint** — the roof outline as the model traced it — not
a point.

- Source: [GlobalMLBuildingFootprints](https://github.com/microsoft/GlobalMLBuildingFootprints) —
  30,344 gzipped files, 117 GB compressed, indexed by one `dataset-links.csv`. No credentials.
- Coverage: 225 regions worldwide; loaded release `2026-02-03`, newest published `2026-11-12`
  (30,108 files, 1,397,219,933 buildings, ~114 GB)
- Updates: weekly check. A new release fails the check with the command that moves to it; see
  [Moving to a new release](#moving-to-a-new-release)
- License: [ODbL](https://opendatacommons.org/licenses/odbl/)

## Tables

| Table | Rows | Description |
|---|---|---|
| `microsoft_buildings` | ~1.4 B | one building: its footprint, centroid, area |
| `microsoft_buildings_files` | 30,344 | the load ledger, one row per quadkey file |

## Why this and not `overture`

[`overture`](../overture/) carries the **centroid** of a comparable set of buildings (Overture
ingests these footprints among other sources) and is the right table when a position is enough.
This one has the geometry, so it can answer what a centroid cannot: how big is a building, which
way does it face, how much of this city is under a roof.

```sql
-- The footprint size distribution of central Tokyo.
SELECT round(quantiles(0.1, 0.5, 0.9)(area_m2)) AS p10_p50_p90, count()
FROM datasets.microsoft_buildings
WHERE lat BETWEEN 35.60 AND 35.75 AND lon BETWEEN 139.65 AND 139.85;
```

Sorted on `mortonEncode(mercator_x, mercator_y)` like every spatial table here, so a bounding-box
query reads a few contiguous ranges instead of scanning the world.

## Height and confidence are mostly absent, and the source writes that as -1

Microsoft fills `height` only where it had stereo imagery, and scores `confidence` only for
regions extracted by the newer models. In a sample of US, Japanese, Nigerian and German tiles,
height was present for **two buildings in five thousand**. Both are `Nullable` and -1 becomes
`NULL` — a building of height -1 is not a building at ground level, and averaging the sentinel
in would put every city underground. The monitor asserts no -1 survives.

## Every footprint is a single ring

These are traced roof outlines, so they have no courtyards or inner rings — which is why the
column is a `Ring` rather than a `Polygon`. That is an assumption about the source rather than a
law, so the loader **refuses a file** containing a multi-ring feature instead of quietly keeping
the outer ring and dropping the hole, and the ledger records the count it rejected on.

## Area is derived and approximate

The source gives no area. It is computed from the ring: Cartesian area in square degrees, scaled
by the length of a degree and the cosine of the latitude. That equirectangular approximation is
accurate to far better than the tracing error at the size of a building, and would be badly
wrong at the size of a country. `Float32`, because nothing about a traced outline justifies more.

The monitor cross-checks it against each footprint's own bounding box — a polygon can be at most
as large as the box around it — which is what would catch a scaling factor rather than a shape.

## Loading

```
microsoft_buildings/populate/run.sh            # ~a day at MSB_JOBS=3
MSB_ONLY=Japan,Germany microsoft_buildings/populate/run.sh
MSB_LIMIT=50 microsoft_buildings/populate/run.sh
```

A file is the unit of work — 30,344 of them, between a few kilobytes and 292 MB — recorded in
`microsoft_buildings_files` with both the line count of the decompressed GeoJSONL and what
`query_log` says arrived. They must be equal; a file that loaded nine tenths of its buildings
would leave a hole in the map that no query would report as an error.

The files are named `.csv.gz` and are **not CSV** — every line is a GeoJSON Feature. Read as CSV
they appear to parse, since a line with no comma is one field, and you get a table of JSON text.

A release is refused rather than mixed: Microsoft reissues the whole collection instead of
patching it, so two releases in one table would stack two vintages of the same city.

## Moving to a new release

```
MSB_UPGRADE=1 microsoft_buildings/update/run.sh     # ~a day; rerun the same command after a failure
```

This builds the new release in `microsoft_buildings_next` and `microsoft_buildings_files_next`
beside the current one, which stays readable throughout. Those tables survive between runs, so a
failure costs only the files that failed. A staged build of an older release than the index now
names is dropped and started over. Once every file in the index is staged and the row counts
reconcile, both tables are swapped in with `replace_from_staging`, which first merges the
staging table into one part, as the live table is. Then publish. With `MSB_ONLY` or `MSB_LIMIT`
set, the build is staged but never swapped in.

Without `MSB_UPGRADE=1`, a run that finds a new release exits with an error instead of starting
a 120 GB reload unasked.

**There is no stable URL for the latest release.** Microsoft has moved the hosting twice, to
`minedbuildings.z5.web` on 2024-11-07 and to `bfppub.blob` on 2026-07-24. Each time the old
`dataset-links.csv` stayed where it was, frozen. Polling the frozen one is how this table
reported "every file is already loaded" every week from July to November 2026 while three
releases went by. On the new host every release has its own dated index, so the loader reads
the newest index URL out of the README's changelog. It fails if the changelog announces a
release newer than any index the README links to, which is what the next move will look like.
`MSB_INDEX=<url>` overrides the discovery.

Two parser changes came with the 2026-11-12 release:

- Unmeasured `height` and `confidence` are now JSON `null` rather than -1. Both spellings are
  read as NULL. `JSONExtractFloat` turns a null into 0, which would have made every unmeasured
  building 0 m tall.
- The new file URLs are `<date>/global-buildings.geojsonl/...`, without the old
  `global-buildings/<date>/` prefix the release date used to be read from.

## See also

- [`overture`](../overture/) — centroids of a comparable set, with class and roof shape
- [`osm`](../osm/) — the raw OpenStreetMap nodes these are often compared against
- [`kontur_population`](../kontur_population/) — population on a grid, the natural denominator
  for built density
