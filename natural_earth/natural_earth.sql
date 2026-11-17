-- Natural Earth: every vector layer, every scale, in one table.
--
-- Public-domain map data, drawn by hand by cartographers for making maps at 1:10,000,000,
-- 1:50,000,000 and 1:110,000,000. It is what you reach for when you want a country outline, a
-- coastline or a river and do not want to download the planet: 206 layers, three scales, 1.1 GiB
-- of source.
--
-- **One table, because `Geometry` is a type.** A country is a MultiPolygon, a coastline a
-- MultiLineString and a city a Point, and a column of type `Geometry` holds any of them, so the
-- 206 layers do not have to be split by shape - or, worse, into 206 tables. `layer` and `scale`
-- say which file a row came from and the geo functions work on the column directly:
-- `pointInPolygon(p, geom[1])` behaves exactly as it does on a typed MultiPolygon column.
--
-- **Name the shape for anything higher-order.** `arrayExists(..., geom)` is refused - "Argument 2
-- of function arrayExists must be Array. Found Geometry instead" - and the way through is the
-- subcolumn: `geom.MultiPolygon`, `geom.MultiLineString`, `geom.Point`. It is resolved per row
-- and is NULL where the row is another shape.
--
-- A cast is not the way through. `geom::MultiPolygon` is resolved once for the whole column, and
-- this column holds every shape at once, so it fails with "CAST AS Array can only be performed
-- between same-dimensional array types" - and it fails even behind a
-- `WHERE geometry_type = 'MultiPolygon'`, because a filter does not change a column's type. It
-- does work on a table that happens to hold one shape, which is how it looked right in a test
-- and wrong on the real data.
--
-- **`geometry_type` is not decoration.** `Geometry` is a union by shape and not a tagged one: a
-- Polygon and a MultiLineString are both stored as an array of arrays of points and read back
-- identically, so nothing in the value says which it was. This column is the source's own answer,
-- and it is the only thing that distinguishes two rings of a lake from two separate rivers.
--
-- The singular forms are normalised to the plural ones - a Polygon is stored as a MultiPolygon of
-- one, a LineString as a MultiLineString of one - so that every row of a given layer has the same
-- shape and a query does not have to branch. `geometry_type` still records what the source said.
-- This is not hypothetical: the 110m countries layer alone holds 148 Polygons and 29
-- MultiPolygons.
--
-- See `natural_earth_layers` for what layers exist and which attributes each one carries.
ATTACH TABLE datasets.natural_earth UUID 'e0b5c30c-3a90-5772-b20a-ca2fe04b73eb'
(
    scale LowCardinality(String) COMMENT 'Which of the three Natural Earth scales this feature is drawn for: 10m, 50m or 110m. Not three resolutions of one shape - each is generalised separately, so the 110m coastline has fewer vertices AND a different shape, with small islands dropped rather than sampled',
    layer LowCardinality(String) COMMENT 'The Natural Earth layer, without the ne_<scale>_ prefix: admin_0_countries, populated_places, rivers_lake_centerlines, ...',
    name String COMMENT 'Best-effort display name, from whichever of NAME_EN, NAME, ADMIN or name the layer happens to use. Empty for features that have none, which is most of the physical ones',
    featurecla LowCardinality(String) COMMENT 'Natural Earth''s own classification: "Admin-0 country", "Lake", "River". Present on nearly every layer and the most useful filter after `layer`',
    geometry_type LowCardinality(String) COMMENT 'What the source called this shape: Point, MultiPoint, LineString, MultiLineString, Polygon or MultiPolygon. Needed because the stored value cannot tell you - see the note above',
    properties Map(String, String) COMMENT 'Every attribute the source carries, verbatim and unparsed. Strings because the 206 layers do not agree on types, and the countries layer alone has 168 keys, most of them the name in another language. Cast what you need: properties[''POP_EST'']::Float64',
    geom Geometry COMMENT 'The shape, in WGS 84 degrees. Point for places, MultiLineString for lines, MultiPolygon for areas'
)
ENGINE = MergeTree
ORDER BY (scale, layer, name)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
