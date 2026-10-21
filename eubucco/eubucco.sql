-- EUBUCCO: 202 million European buildings with height, age and use, in one schema.
--
-- Fifty national and regional cadastres plus OpenStreetMap, harmonised by TU Berlin and PIK
-- into a single database covering 26 EU countries and Switzerland - 378 regions and 40,829
-- cities. It is the only pan-European building dataset that carries ATTRIBUTES rather than
-- just outlines, which is what makes it worth having beside
-- [microsoft_buildings](../microsoft_buildings/) and [overture](../overture/).
--
--     -- The age of a city's building stock.
--     SELECT intDiv(construction_year, 10) * 10 AS decade, count()
--     FROM datasets.eubucco WHERE country = 'NLD' AND construction_year > 1800
--     GROUP BY decade ORDER BY decade
--
-- THE ATTRIBUTES ARE PATCHY BY COUNTRY, NOT BY ACCIDENT. A building has a height, an age or a
-- type where the cadastre it came from recorded one. The Netherlands has a construction year
-- for every one of its 9.7 million buildings; Cyprus and Luxembourg have none at all. Across
-- the whole set the authors report 73% with height, 24% with age and 46% with type. Any
-- average over a column here is an average over the countries that happen to record it, which
-- is rarely the question anyone means to ask - group by `country` first.
--
-- MALTA IS MISSING. The source covers the EU-27 and Switzerland, but what it actually ships is
-- 26 member states plus Switzerland: there is no MLT file. The monitor asserts 27 countries so
-- that a future release adding Malta - or losing a country - is noticed.
--
-- `type` IS THE HARMONISED VOCABULARY AND `type_source` IS WHAT THE CADASTRE SAID. The first
-- is one of residential, non-residential or unknown, comparable across borders; the second is
-- the national classification it was mapped from - '4_1_office', '2_agriculture' - which is
-- finer but means different things in different countries.
--
-- CONSTRUCTION YEARS INCLUDE OBVIOUS NONSENSE. The source calls the column `age` and stores a
-- year; the Dutch cadastre alone offers buildings built in year 5. Values are kept as
-- published - filtering them is an analysis decision, not a loading one - so filter on a
-- plausible range before averaging.
ATTACH TABLE datasets.eubucco UUID '4d1570df-b4cc-5701-b96a-fbf152b9c6e3'
(
    country LowCardinality(String) COMMENT 'ISO 3166-1 alpha-3, from the file the row came from',
    -- EUBUCCO's own identifier. It encodes the version and the region path:
    -- 'v0.1-ESP.1.4.1.4_1-990' is Spain, region 1.4.1.4_1, building 990.
    id String,
    id_source String COMMENT 'The identifier the national cadastre uses, where there is one',
    height Nullable(Float32) COMMENT 'Metres',
    construction_year Nullable(Int16) COMMENT 'The source calls this "age"; it is a year',
    type LowCardinality(String) COMMENT 'residential, non-residential or unknown',
    type_source LowCardinality(String) COMMENT 'The national class it was mapped from',
    area_m2 Float32 COMMENT 'Footprint area, computed here from the outline',
    lat Float64 COMMENT 'Centre of the footprint bounding box',
    lon Float64,
    -- The outline in WGS 84 longitude/latitude order. The first ring is the outside and any
    -- others are holes; courtyards are rare here but real - Cyprus alone has 696 of them.
    footprint Polygon,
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
-- contiguous granules rather than a continent. The country is recoverable from the position,
-- so it does not need to lead the key.
ORDER BY mortonEncode(mercator_x, mercator_y)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
