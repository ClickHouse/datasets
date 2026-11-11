-- Weekly mean CO2 at Mauna Loa since May 1974, with GML's own comparisons.
--
--     SELECT week, average, average - one_year_ago AS change FROM datasets.noaa_gml_weekly
--     ORDER BY week DESC LIMIT 10
--
-- A week runs Sunday to Saturday and is dated by its Sunday. `one_year_ago` is the week exactly
-- 365 days earlier and `ten_years_ago` 3,653 days earlier, so neither starts on a Sunday; both
-- are as GML computed them. `increase_since_1800` is against GML's pre-industrial reference.
-- -999.99 in the source is NULL here. The last several months are preliminary.
ATTACH TABLE datasets.noaa_gml_weekly UUID '626d386b-9350-5c9d-97b7-92b63a96fb0c'
(
    gas LowCardinality(String),                 -- 'co2'
    site LowCardinality(String),                -- 'mlo'
    week Date32,                                -- the Sunday the week starts on
    decimal Float64,
    average Nullable(Float64),                  -- ppm
    ndays UInt8,                                -- days with data in the week
    one_year_ago Nullable(Float64),
    ten_years_ago Nullable(Float64),
    increase_since_1800 Nullable(Float64),
    unit LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY (gas, site, week)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
