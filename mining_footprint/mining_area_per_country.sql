-- Maus et al.'s own summary of their polygons by country, as the CSV beside each GeoPackage
-- ships it.
--
-- It is derivable from `mining_polygons`, and it is loaded anyway because it is the source's
-- count: the monitor compares the polygons it loaded against it, country by country, which is
-- the check that catches a short read of a GeoPackage. Tang & Werner publish no such table.
ATTACH TABLE datasets.mining_area_per_country UUID '9990f1ac-e6be-59d3-97f6-d2793c9eb7e2'
(
    source LowCardinality(String) COMMENT 'maus_v1 or maus_v2',
    iso3 LowCardinality(String) COMMENT 'ISO 3166-1 alpha-3 country code',
    country LowCardinality(String) COMMENT 'Country name as the source writes it',
    area_km2 Float64 COMMENT 'Total mapped mining area in the country, square kilometres',
    n_features UInt32 COMMENT 'Number of polygons in the country'
)
ENGINE = MergeTree
ORDER BY (source, iso3)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
