-- The PLATEAU datasets: one row per municipality and survey year, from FLATEAU's STAC index.
--
-- This is what the other plateau_ tables cover. A municipality appears once, at the fiscal year
-- of its latest survey; `buildings` and the row counts are what FLATEAU's manifest states, and
-- the loader refuses a load whose tables disagree with them.
--
--     -- Coverage by prefecture: how many municipalities and buildings, and how recent.
--     SELECT substring(city_code, 1, 2) AS prefecture_code, count() AS municipalities,
--            sum(buildings) AS buildings, min(fiscal_year), max(fiscal_year)
--     FROM datasets.plateau_datasets GROUP BY prefecture_code ORDER BY buildings DESC
ATTACH TABLE datasets.plateau_datasets UUID 'edb21009-a2c7-5b23-838b-e322c4990011'
(
    item_id String COMMENT 'FLATEAU item and folder name, e.g. yokohama-shi-14100',
    dataset_id String COMMENT 'PLATEAU dataset id, e.g. plateau-14100-yokohama-shi-2024',
    city_code LowCardinality(String) COMMENT 'Five-digit JIS municipality code',
    fiscal_year UInt16 COMMENT 'Japanese fiscal year of the survey, April to March',
    spec_version LowCardinality(String) COMMENT 'PLATEAU product specification: v3, v4 or v5',
    title String COMMENT 'e.g. Yokohama Shi 2024',
    title_ja String,
    area_ja String COMMENT 'The area covered, in Japanese',
    period_start Date COMMENT 'Start of the fiscal year',
    period_end Date COMMENT 'End of the fiscal year',
    buildings UInt32 COMMENT 'Rows in plateau_buildings for this dataset',
    detail_rows Nullable(UInt32) COMMENT 'Rows in plateau_building_details',
    large_customer_facility_rows Nullable(UInt32) COMMENT 'Rows in plateau_large_customer_facilities; NULL where there are none',
    risk_rows UInt32 COMMENT 'Rows in plateau_building_risks, all hazards',
    west Float64 COMMENT 'Bounding box, degrees',
    south Float64,
    east Float64,
    north Float64,
    created DateTime64(6, 'UTC') COMMENT 'When FLATEAU created the item',
    updated DateTime64(6, 'UTC') COMMENT 'When FLATEAU last updated it',
    url String COMMENT 'The folder of Parquet files on Source Cooperative'
)
ENGINE = MergeTree
ORDER BY city_code
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
