-- Monthly means of the four greenhouse gases, global and at Mauna Loa.
--
--     SELECT month, average, trend FROM datasets.noaa_gml_monthly
--     WHERE gas = 'co2' AND site = 'global' ORDER BY month
--
-- `site = 'global'` is GML's global average over marine surface sites of its cooperative flask
-- network - CO2 from 1979, CH4 from mid-1983, N2O from 2001, SF6 from 1997. `site = 'mlo'` is
-- CO2 at Mauna Loa from March 1958: Scripps (C. D. Keeling) until April 1974, NOAA since, and
-- the Maunakea Observatories from December 2022 to 4 July 2023 while the volcano had the
-- observatory shut.
--
-- `trend` is the seasonal cycle removed: GML's "trend" column in the global files and its
-- "deseasonalized" column in the Mauna Loa one. These are the two lines of the charts at
-- gml.noaa.gov/ccgg/trends.
--
-- The source's placeholders (-9.99 for an uncertainty not yet computed, -1 days, a negative
-- standard deviation for an interpolated month) are NULL here. At Mauna Loa a month with a
-- NULL `ndays` and a non-NULL `average` is either Scripps-era or interpolated by NOAA; GML does
-- not distinguish the two in the file.
ATTACH TABLE datasets.noaa_gml_monthly UUID '0ccf75d3-d7d6-505c-adaa-b68be09e8f6e'
(
    gas LowCardinality(String),                 -- 'co2', 'ch4', 'n2o', 'sf6'
    site LowCardinality(String),                -- 'global', 'mlo'
    month Date32,                               -- the first day of the month
    decimal Float64,                            -- GML's decimal year, the middle of the month
    average Float64,                            -- dry-air mole fraction, in `unit`
    average_unc Nullable(Float32),              -- 1 sigma; at Mauna Loa the uncertainty of the monthly mean
    trend Float64,                              -- seasonal cycle removed
    trend_unc Nullable(Float32),                -- global only
    ndays Nullable(UInt8),                      -- Mauna Loa only: days with data in the month
    sdev Nullable(Float32),                     -- Mauna Loa only: standard deviation of the daily means
    unit LowCardinality(String)                 -- 'ppm' for CO2, 'ppb' for CH4 and N2O, 'ppt' for SF6
)
ENGINE = MergeTree
ORDER BY (gas, site, month)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
