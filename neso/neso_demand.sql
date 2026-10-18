-- Great Britain's electricity demand, half hour by half hour since 2001, from the system operator.
--
-- NESO (National Energy System Operator, formerly National Grid ESO) publishes what it metered:
-- transmission demand, the two embedded generation series it has to estimate rather than measure,
-- pumped storage, and the flow on every interconnector to the continent and to Ireland.
--
--     -- The decline of British electricity demand, which peaked in 2005 and has fallen a third.
--     SELECT toYear(time) AS y, round(avg(value) / 1000, 1) AS mean_gw
--     FROM datasets.neso_demand WHERE series = 'ND' GROUP BY y ORDER BY y
--
-- EMBEDDED GENERATION IS AN ESTIMATE, AND IT IS THE INTERESTING PART. Britain has about 17 GW of
-- solar and 6 GW of wind connected to distribution networks rather than to the transmission
-- system, which means the operator cannot see it: it shows up as demand that did not happen. The
-- EMBEDDED_SOLAR_GENERATION and EMBEDDED_WIND_GENERATION series are NESO's own estimate of it,
-- and they are why national demand now has a midday dent on a sunny Sunday.
--
-- `ND` is national demand as metered on the transmission system. `TSD` is transmission system
-- demand, which adds station transformer load, pumping and interconnector exports. Neither is
-- what the country consumed; for that, add the embedded estimates.
--
-- LONG, NOT WIDE, because the source is not. Interconnectors arrive: IFA2 and NSL in 2021,
-- ElecLink in 2022, Viking in 2023, Greenlink in 2024. The published CSV grows a column each
-- time and backfills the old years with `NA`, so a wide table here would be a schema change every
-- time Britain plugged in another cable. A row per (time, series), and `NA` is stored as nothing
-- at all rather than as zero - there was no Viking Link in 2001 and a flow of zero would be a
-- claim that there was and it carried nothing.
ATTACH TABLE datasets.neso_demand UUID 'ea263e1c-968e-5179-916b-3d22960a4d53'
(
    time DateTime,                              -- start of the settlement period, UTC
    -- As published. A settlement day is the LOCAL day, so it has 46 periods on the morning the
    -- clocks go forward and 50 on the morning they go back - which is why `time` is computed from
    -- these two rather than the other way round. See the README.
    settlement_date Date,
    settlement_period UInt8,                    -- 1..50
    -- NESO's current-year file is a live feed and it carries rows it has not metered yet, marked
    -- `F` in a FORECAST_ACTUAL_INDICATOR column that the historical files do not have. A loader
    -- that ignored it would put forecasts in a table of measurements and nothing downstream
    -- would be able to tell. 0 is an actual, which is also what every row from a historical file
    -- is; 1 is a forecast that has not been replaced by an outturn yet.
    is_forecast UInt8,
    -- ND, TSD, ENGLAND_WALES_DEMAND, EMBEDDED_WIND_GENERATION, EMBEDDED_WIND_CAPACITY,
    -- EMBEDDED_SOLAR_GENERATION, EMBEDDED_SOLAR_CAPACITY, NON_BM_STOR, PUMP_STORAGE_PUMPING,
    -- SCOTTISH_TRANSFER, and one *_FLOW per interconnector.
    series LowCardinality(String),
    value Int32                                 -- MW; negative is an export or a reverse flow
)
ENGINE = MergeTree
-- No PARTITION BY. Every partition is a separate set of objects to create, merge and delete on a
-- disk that manages a few object operations a second, and parts never merge across a partition
-- boundary - so the column that would have been the partition key goes at the front of the sort
-- key instead, where it prunes just as well and costs nothing.
PARTITION BY tuple()
ORDER BY (series, time)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
