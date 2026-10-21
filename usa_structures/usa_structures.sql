-- Every building in the United States larger than 450 square feet: about 125 million of them.
--
-- Oak Ridge National Laboratory traced these from 1.1 petabytes of imagery for FEMA, and unlike
-- a model's raw output they carry attributes a responder needs - what the building is for, how
-- tall it is, the ground elevation at its highest and lowest corner, and the address.
--
--     -- How much of a state's floor area is residential.
--     SELECT occupancy, sum(area_m2) FROM datasets.usa_structures
--     WHERE state = 'LA' GROUP BY occupancy ORDER BY 2 DESC
--
-- THE FOOTPRINT IS A MultiPolygon AND THAT IS NOT PEDANTRY HERE. Most buildings are one ring,
-- but 0.8% have holes - courtyards, light wells, the gap inside a ring-shaped block - and
-- 0.07% are genuinely several pieces under one record. Keeping only the outer ring, as
-- [microsoft_buildings](../microsoft_buildings/) does, would silently fill in every courtyard
-- in the country. `footprint[1][1]` is the outer ring of the first part when that is all you
-- want.
--
-- OCCUPANCY IS A GUESS WITH A METHOD ATTACHED. `occupancy` is one of nine classes and
-- `validation_method` says how it was arrived at - from a parcel database, from imagery, or
-- not at all. A building whose class came from imagery alone is a building nobody checked.
--
-- THE SAME AREA IS GIVEN TWICE, in square metres and square feet, exactly convertible. Both
-- are the source's columns and the pair is what the monitor uses to notice a column shift.
--
-- ELEVATION IS OF THE GROUND, NOT THE ROOF. `elev_high` and `elev_low` are the adjacent ground
-- at the building's highest and lowest corner - a flood model wants the low one - while
-- `height` is the structure itself.
ATTACH TABLE datasets.usa_structures UUID '61018323-6639-5ef6-9d24-a4e7097d9624'
(
    uuid String COMMENT 'ORNL identifier, stable across releases',
    build_id Nullable(Int32),
    -- One of: Residential, Commercial, Industrial, Education, Government, Agriculture,
    -- Assembly, Utility and Misc, Unclassified.
    occupancy LowCardinality(String),
    primary_occupancy LowCardinality(String),
    secondary_occupancy LowCardinality(String),
    outbuilding LowCardinality(String) COMMENT 'Whether ORNL judged it an outbuilding',
    address String,
    city String,
    state LowCardinality(String),
    zip LowCardinality(String),
    fips LowCardinality(String) COMMENT 'State+county FIPS',
    census_block String,
    height Nullable(Float32) COMMENT 'Structure height, metres',
    area_m2 Nullable(Float32),
    area_sqft Nullable(Float32),
    elev_high Nullable(Float32) COMMENT 'Adjacent ground elevation at the highest corner, metres',
    elev_low Nullable(Float32) COMMENT 'Adjacent ground elevation at the lowest corner, metres',
    source LowCardinality(String) COMMENT 'Where the outline came from',
    validation_method LowCardinality(String),
    image_name String COMMENT 'The scene it was traced from',
    image_date Nullable(Date),
    prod_date Nullable(Date) COMMENT 'When ORNL produced the record',
    usng String COMMENT 'US National Grid reference',
    remarks String,
    lat Float64,
    lon Float64,
    -- The outline in WGS 84 longitude/latitude order. Array of parts, each an array of rings,
    -- the first ring the outside and any others holes.
    footprint MultiPolygon,
    mercator_x UInt32 MATERIALIZED 0xFFFFFFFF * ((lon + 180) / 360),
    mercator_y UInt32 MATERIALIZED 0xFFFFFFFF * ((1 / 2) - ((log(tan(((least(greatest(lat, -85.0511), 85.0511) + 90) / 360) * pi())) / pi()) / 2)),
    INDEX idx_x mercator_x TYPE minmax,
    INDEX idx_y mercator_y TYPE minmax
)
ENGINE = MergeTree
-- No PARTITION BY. Every partition is a separate set of objects to create, merge and delete on
-- a disk that manages a few object operations a second, and parts never merge across a
-- partition boundary.
-- Morton order on the web-mercator position, as every other footprint table here: buildings
-- near each other on the ground end up near each other on disk, so a bounding box reads a few
-- contiguous granules instead of the whole country.
ORDER BY mortonEncode(mercator_x, mercator_y)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
