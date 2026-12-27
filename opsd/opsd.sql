-- Open Power System Data: European electricity load, wind, solar and day-ahead prices, hourly.
--
-- OPSD took ENTSO-E's transparency platform - which is comprehensive, authoritative, and a misery
-- to work with - and published a cleaned, harmonised, gap-filled version as one CSV. For the years
-- it covers it is the standard European load-and-renewables dataset, and most published European
-- load-forecasting results are measured against it.
--
--     -- What a windy winter week does to German prices.
--     SELECT toStartOfDay(time) AS d,
--            avgIf(value, variable = 'price_day_ahead') AS eur_mwh,
--            sumIf(value, variable = 'wind_generation_actual') / 1000 AS wind_gwh
--     FROM datasets.opsd WHERE country = 'DE' AND zone = 'LU' AND time >= '2020-02-01'
--     GROUP BY d ORDER BY d
--
-- It stopped in 2020. The last package is 2020-10-06 and the data runs to 2020-09-30T23:00Z. OPSD
-- was a research project, its funding ended, and nothing has been published since. This is an
-- archive, not a feed, and the loader says so rather than checking daily for a file that will not
-- come. For current European data the live equivalents are ENTSO-E's own platform (free, but it
-- wants an API token), Energy-Charts and SMARD.
--
-- Long, not wide. The source is 300 columns of `DE_50hertz_wind_onshore_generation_actual` against
-- 50,401 hourly rows. That shape suits a spreadsheet and nothing else: every new country is a
-- schema change, every query naming a country names a column, and 70% of the cells are empty
-- because not every country reports every variable for every year. One row per (hour, country,
-- zone, variable) is the same data with none of that, and ClickHouse compresses the repeated keys
-- to nothing.
--
-- The decomposition of a column name is recorded in opsd_columns, because the only way to read
-- `DE_50hertz_wind_onshore_generation_actual` is to know the vocabulary of variables and treat
-- whatever is left as a zone - and a vocabulary is a thing that should be checkable rather than
-- buried in a regex.
ATTACH TABLE datasets.opsd UUID 'b5967303-a697-5328-8337-71094d365382'
(
    time DateTime,                              -- start of the hour, UTC
    country LowCardinality(String),             -- ISO-3166 alpha-2; 32 of them
    -- A bidding zone or a TSO control area: '50hertz', 'amprion', 'tennet', 'transnetbw' for the
    -- four German TSOs, 'NORD'/'CSUD'/'SICI' and friends for the Italian zones, '1'..'5' for the
    -- Norwegian and Swedish ones, 'sem' for the all-Ireland market. '' means the whole country,
    -- which is the row most queries want - except for prices, which are set per bidding zone:
    -- Germany's are under 'LU', the zone it shares with Luxembourg.
    zone LowCardinality(String),
    -- load_actual_entsoe_transparency, load_forecast_entsoe_transparency, price_day_ahead,
    -- solar_generation_actual, wind_generation_actual, wind_onshore_generation_actual,
    -- wind_offshore_generation_actual, and the _capacity and _profile variants of each.
    variable LowCardinality(String),
    -- Megawatts for load and generation, EUR/MWh for price_day_ahead, MW for capacity, and a
    -- dimensionless 0-1 fraction for the _profile columns. Four units in one column, which is the
    -- cost of the long shape; `variable` is what tells them apart.
    value Float64
)
ENGINE = MergeTree
-- No PARTITION BY. Fifteen million rows over six years is one small table, and a partition per
-- year would be six sets of objects to manage for a dataset that is never written to again.
-- Country first: almost every question about this data is about one country or a few, and the
-- variable next because asking for load without also reading prices is the common case.
ORDER BY (country, zone, variable, time)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
