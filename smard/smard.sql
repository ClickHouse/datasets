-- SMARD: the electricity market data of the German federal network regulator, 15-minute resolution.
--
--     -- How much of the 50Hertz zone's consumption its wind covered, by year.
--     SELECT toYear(time, 'Europe/Berlin') AS year,
--            round(100 * sumIf(value, category = 'actual_generation' AND series LIKE 'wind%')
--                      / sumIf(value, category = 'actual_consumption' AND series = 'grid_load'), 1) AS wind_percent
--     FROM datasets.smard FINAL
--     WHERE region = '50Hertz' AND category IN ('actual_generation', 'actual_consumption')
--     GROUP BY year ORDER BY year
--
-- One row per interval of one series in one region. Values are ENERGY per quarter of an hour, in
-- MWh, not power: multiply by four for the average MW. The one exception is the series `price` of
-- `balancing_energy`, in EUR/MWh. Units and original titles are in smard_series.
--
-- An interval the source shows as "-" has no row. That is not the same as a zero, which is kept.
--
-- The source revises its numbers, and a revision is inserted as a newer row under the same key,
-- so read with FINAL (or argMax(value, updated_at)) when the last digit matters.
ATTACH TABLE datasets.smard UUID '41e3dad9-7555-5c3e-88d1-49c5e124f9c9'
(
    -- DE, AT, LU; DE-LU and DE-AT-LU; 50Hertz, Amprion, TenneT, TransnetBW, APG (Austria), Creos (Luxembourg).
    region LowCardinality(String),
    -- 'country', 'bidding_zone' or 'control_area'. The regions overlap - 50Hertz is a part of DE,
    -- which is a part of DE-LU - so never sum over more than one scope.
    scope LowCardinality(String),
    -- actual_generation, actual_consumption, forecasted_generation_day_ahead,
    -- generation_forecast_intraday, forecasted_consumption, scheduled_commercial_exchanges,
    -- cross_border_physical_flows, balancing_energy
    category LowCardinality(String),
    -- lignite, wind_onshore, photovoltaics, grid_load, residual_load, …; for the two flow
    -- categories 'export', 'import' (negative) and 'net_export'
    series LowCardinality(String),
    partner LowCardinality(String),             -- the other side of a flow, 'France'; otherwise empty
    time DateTime CODEC(Delta, ZSTD),           -- start of the interval, UTC; the source's years are German ones
    value Float64 CODEC(ZSTD),
    updated_at DateTime DEFAULT now() CODEC(ZSTD)   -- when this value was loaded
)
ENGINE = ReplacingMergeTree(updated_at)
ORDER BY (category, region, series, partner, time)
SETTINGS disk = 'datasets', refresh_parts_interval = 300;
