-- Energy-Charts: European electricity generation, load and renewable shares, 15-minute resolution.
--
-- Fraunhofer ISE has been collecting, harmonising and publishing European electricity data since
-- 2011. The REST API behind energy-charts.info is the one way to get ENTSO-E's transparency data
-- without an ENTSO-E token - no key, no registration, 39 countries, back to 2015.
--
--     -- The day Germany ran on sunshine.
--     SELECT toStartOfHour(time) AS h,
--            sumIf(value, series = 'solar') / 1000 AS solar_gw,
--            sumIf(value, series = 'load')  / 1000 AS load_gw
--     FROM datasets.energy_charts
--     WHERE country = 'de' AND time >= '2025-06-21' AND time < '2025-06-22'
--     GROUP BY h ORDER BY h
--
-- ONE ROW PER MEASUREMENT, not per timestamp. The source returns a column per production type and
-- the set of types differs by country and by year - Germany has lignite and offshore wind, Cyprus
-- has neither - so a wide table would be a schema change every time a country commissioned a new
-- kind of power station. A row per (country, time, series) is the same data with none of that.
--
-- WHAT IS MISSING IS NOT ZERO. A country that does not report geothermal has no geothermal row,
-- rather than a row of zero: the source sends null and a null is kept as an absence. Geothermal
-- output of zero and no geothermal plants are different facts and they look identical once you
-- store the second as the first.
--
-- TWO UNITS. Everything is megawatts except the two renewable-share series, which are percent -
-- hence the `unit` column, which is what tells them apart. They are the only reason this table is
-- not single-unit, and they are kept because Fraunhofer's definition of "renewable" is theirs and
-- not reconstructible from the production types alone.
ATTACH TABLE datasets.energy_charts UUID 'f6e3cd15-3ee6-5c93-927a-96c47ca98725'
(
    -- Lower-case ISO-3166 alpha-2 as the API uses it, plus two aggregates - see `scope`.
    country LowCardinality(String),
    -- The same trap EIA-930 sets: the country field holds aggregates as well as countries. 'eu' is
    -- the European Union and 'all' is every country the platform covers, and both are made of the
    -- individual countries that sit beside them in this column. A GROUP BY without a filter on
    -- scope counts the same megawatt three times. 'country' is a real country; 'aggregate' is 'eu'
    -- or 'all'.
    scope LowCardinality(String),
    time DateTime,                              -- start of the interval, UTC
    -- biomass, fossil_gas, fossil_brown_coal_lignite, hydro_run_of_river, nuclear, solar,
    -- wind_onshore, wind_offshore, load, residual_load, cross_border_electricity_trading,
    -- renewable_share_of_load, renewable_share_of_generation, and the rest. The full set for each
    -- country, with its human-readable name, is in energy_charts_series.
    series LowCardinality(String),
    unit LowCardinality(String),                -- 'MW', or '%' for the two share series
    value Float64
)
ENGINE = MergeTree
-- A partition per country-year, because that is exactly the loader's unit of work: one request
-- covers one country's one year, so re-loading it is one atomic REPLACE PARTITION and needs no
-- mutation - which plain_rewritable does not support. Thirty-nine countries over a dozen years is
-- a few hundred partitions, which is the right side of the line; a partition per request would be
-- thousands and object storage does five to ten operations a second.
PARTITION BY (country, toYear(time))
-- scope first so that "real countries only" is a prefix rather than a scan, then country and
-- series, because every question here is about one country's one technology over time.
ORDER BY (scope, country, series, time)
SETTINGS disk = 'energy_charts', refresh_parts_interval = 3600;
