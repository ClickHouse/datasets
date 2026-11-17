# Natural Earth — public-domain map data at three scales

The vector map data cartographers reach for when they need a country outline, a coastline or a
river and do not want to download the planet. Built by hand, by people, for making maps at
1:10,000,000, 1:50,000,000 and 1:110,000,000 — 206 layers, all three scales, 1.1 GiB of source
in total.

- Source: [naturalearthdata.com](https://www.naturalearthdata.com/downloads/), loaded from the
  project's own GeoJSON repository, [nvkelso/natural-earth-vector](https://github.com/nvkelso/natural-earth-vector),
  pinned at **v5.1.2**
- Rows: ~**560 k** features
- Updates: none scheduled. Natural Earth releases rarely and the shapes are the dataset — a
  coastline that changed under a query would be worse than one that is a release behind. Bump
  `NE_REF` in `lib.sh` to move
- License: **public domain**. "No permission is needed to use Natural Earth. Crediting the
  authors is unnecessary." We credit them anyway: Natural Earth is the work of volunteer
  cartographers led by Nathaniel Vaughn Kelso and Tom Patterson

## Tables

| Table | Rows | Description |
|---|---|---|
| `natural_earth` | | Every feature of every layer: countries, coastlines, rivers, cities, lakes, roads, boundaries, parks |
| `natural_earth_layers` | 206 | The catalogue: every layer, its geometry type, feature count and attribute keys |

## One table, because `Geometry` is a type

A table per layer would be 206 tables, and the countries layer alone carries **168 attributes** —
most of them the country's name in another language. Nor do the layers need splitting by shape: a
column of type `Geometry` holds a Point, a MultiLineString or a MultiPolygon equally, so a city
and a coastline and a country sit in the same column. `scale` and `layer` say which file a row
came from, and `properties` is a `Map(String, String)` holding every attribute verbatim.

The geo functions work on it directly — `pointInPolygon(p, geom[1])` behaves exactly as it would
on a typed `MultiPolygon` column.

### Two sharp edges worth knowing

**`Geometry` is a union by shape, not a tagged one.** A Polygon and a MultiLineString are both
stored as an array of arrays of points, and read back identically; nothing in the value says
which it was. That is why `geometry_type` is a column — it is the source's own answer, and the
only thing distinguishing the two rings of a lake from two separate rivers.

**Higher-order array functions need the shape named.** `geom[1]` works, but
`arrayExists(…, geom)` fails with *"Argument 2 of function arrayExists must be Array. Found
Geometry instead"*. The answer is the subcolumn — `geom.MultiPolygon`, `geom.MultiLineString`,
`geom.Point` — which is per row and yields NULL where the row is some other shape:

```sql
WHERE arrayExists(poly -> pointInPolygon(p, poly), geom.MultiPolygon)
```

A **cast** is the thing that does not work here. `geom::MultiPolygon` is resolved once for the
whole column, and this column holds every shape at once, so it fails with *"CAST AS Array can
only be performed between same-dimensional array types"* — and it fails even with
`WHERE geometry_type = 'MultiPolygon'`, because the filter does not change the column's type. It
appears to work on a table that happens to hold one shape, which is exactly how this was nearly
missed.

And walking the parts is usually necessary rather than optional — France is three polygons and
metropolitan France is not the first, so testing `geom[1]` alone finds nothing.

The map is strings because the layers do not agree on types. Cast at the point of use:
`properties['POP_EST']::Float64`. `natural_earth_layers` lists which keys each layer has, so you
do not have to guess.

Two normalisations, so that every row of a layer has the same shape and a query need not branch:
a `Polygon` is stored as a `MultiPolygon` of one and a `LineString` as a `MultiLineString` of one.
`geometry_type` still records what the source said. This is not hypothetical — the 110m countries
layer alone holds 148 of the first and 29 of the second.

## The scales are different maps

`10m`, `50m` and `110m` are not three resolutions of one shape. Each is generalised separately, by
hand, for the zoom it is meant for: the 110m coastline has fewer vertices *and a different shape*
than the 10m one, with small islands dropped and bays smoothed away rather than merely sampled.
Pick the scale for the map you are drawing, and do not expect a feature to have the same geometry —
or to exist at all — at another one. `queries/03_what_the_scales_cost.sql` measures the difference.

## Why GeoJSON and not the Shapefiles

The website serves Shapefiles; the project's repository serves the same data as GeoJSON. The
GeoJSON needs no shapefile reader on the loading machine, and its coordinate arrays go straight
into ClickHouse geo columns through `JSONEachRow` — a GeoJSON MultiPolygon's `[[[[x,y],…]]]` is
exactly `Array(Array(Array(Tuple(Float64, Float64))))`, so nothing is converted to WKT and parsed
back.

## Example queries

See [`queries/`](queries/).
