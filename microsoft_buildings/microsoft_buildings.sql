-- Microsoft's global building footprints: about 1.4 billion buildings, as polygons.
--
-- Machine-extracted from satellite and aerial imagery by Microsoft's Bing Maps team and
-- published under ODbL. This is the actual footprint - the outline of the roof as the model
-- traced it - not a point. [overture](../overture/) carries the centroid of a comparable set
-- (Overture ingests these among other sources) and is the thing to use when a position is
-- enough; this is the thing to use when the shape, the area or the orientation matters.
--
--     -- The footprint area distribution of a city, in square metres.
--     SELECT round(quantiles(0.1, 0.5, 0.9)(area_m2)) AS p10_p50_p90, count()
--     FROM datasets.microsoft_buildings
--     WHERE lat BETWEEN 35.60 AND 35.75 AND lon BETWEEN 139.65 AND 139.85
--
-- HEIGHT AND CONFIDENCE ARE MOSTLY ABSENT, AND THE SOURCE WRITES THAT AS -1. Microsoft fills
-- `height` only where it had stereo imagery to derive it from, and scores `confidence` only for
-- the regions extracted by the newer models - in a sample of US, Japanese, Nigerian and German
-- tiles, height was present for two buildings in five thousand. Both are Nullable here and -1 is
-- NULL, because a building of height -1 is not a building at ground level, and averaging the
-- sentinel in would put every city underground.
--
-- EVERY FOOTPRINT IS A SINGLE RING. These are traced roof outlines, so they have no holes - no
-- courtyards, no inner rings - which is why the column is a `Ring` rather than a `Polygon`. That
-- is an assumption about the source rather than a law, so the loader rejects a feature with more
-- than one ring instead of quietly dropping the hole, and the monitor keeps checking.
--
-- AREA IS DERIVED AND APPROXIMATE. The source gives no area, so it is computed from the ring:
-- the Cartesian area in square degrees, scaled by the length of a degree and the cosine of the
-- latitude. That is an equirectangular approximation, which is accurate to well under a percent
-- at the size of a building and would not be at the size of a country. It is Float32 because
-- nothing about a traced roof outline justifies more precision than that.
ATTACH TABLE datasets.microsoft_buildings UUID '5afa8200-f9c8-5bcb-8514-fe55d1b19c75'
(
    -- Microsoft's own region name, taken from the path of the file this came from: 'UnitedStates',
    -- 'Japan', 'CzechRepublic'. Not an ISO code and not always a country - 'Abyei' is a disputed
    -- territory - so it joins nothing; it is how the source organises its 30,344 files.
    country LowCardinality(String),
    -- The Bing quadkey of the tile, also from the path. Variable length: the deeper the key, the
    -- smaller the tile. The source's spatial partition, kept because it is how a reload of one
    -- area is addressed.
    quadkey String,
    -- The footprint itself, in WGS 84 longitude/latitude order, closed (last point = first).
    footprint Ring,
    -- The centroid of the ring's bounding box, which is what the sort key is built from and what
    -- a query filtering by area of the world should use.
    lat Float64,
    lon Float64,
    mercator_x UInt32 MATERIALIZED 0xFFFFFFFF * ((lon + 180) / 360),
    mercator_y UInt32 MATERIALIZED 0xFFFFFFFF * (1/2 - log(tan((least(greatest(lat, -85.0511), 85.0511) + 90) / 360 * pi())) / 2 / pi()),
    area_m2 Float32,                            -- derived; see above
    height Nullable(Float32),                   -- metres; NULL where the source says -1
    confidence Nullable(Float32)                -- 0..1 from the extraction model; NULL where unscored
)
ENGINE = MergeTree
-- No PARTITION BY. Every partition is a separate set of objects to create, merge and delete on a
-- disk that manages a few object operations a second, and parts never merge across a partition
-- boundary - so the column that would have been the partition key goes at the front of the sort
-- key instead, where it prunes just as well and costs nothing.
-- A Morton curve over the Web Mercator position, which is what every spatial table in this
-- collection uses: it puts buildings that are near each other on the ground near each other on
-- disk, so a bounding-box query reads a few contiguous ranges instead of the whole world.
ORDER BY mortonEncode(mercator_x, mercator_y)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
