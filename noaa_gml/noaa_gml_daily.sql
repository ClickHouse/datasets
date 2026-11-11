-- Daily CO2: measured at Mauna Loa, and smoothed for the globe.
--
--     SELECT date, average FROM datasets.noaa_gml_daily
--     WHERE site = 'mlo' AND date >= today() - 30 ORDER BY date
--
-- Two different things, told apart by `site`:
--
-- - `mlo`: the daily mean measured at Mauna Loa since 19 May 1974 (`average`). Days without a
--   measurement are absent, not zero. The last several months are preliminary.
-- - `global`: GML's daily estimate since 2016, the average of smoothed curves fitted to daily
--   data at its four baseline observatories - Utqiagvik (Barrow), Mauna Loa, American Samoa
--   and the South Pole (`smoothed`, and `trend` with the seasonal cycle removed). This is a
--   different global average from the marine-surface one in noaa_gml_monthly, and the two
--   differ by a few tenths of a ppm.
ATTACH TABLE datasets.noaa_gml_daily UUID 'bac1a2d7-c358-57a5-8597-2433fdcf3a6f'
(
    gas LowCardinality(String),                 -- 'co2'
    site LowCardinality(String),                -- 'mlo', 'global'
    date Date32,
    average Nullable(Float64),                  -- mlo: measured daily mean
    smoothed Nullable(Float64),                 -- global: smoothed curve
    trend Nullable(Float64),                    -- global: seasonal cycle removed
    unit LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY (gas, site, date)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
