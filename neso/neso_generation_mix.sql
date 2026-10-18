-- What Great Britain's electricity was made of, half-hourly since 2009, and what it emitted.
--
-- The dataset behind every "Britain went a week without coal" headline - and it really did, which
-- is visible here as a column that goes to zero and stays there: coal supplied 45% of British
-- electricity in the half hour this table starts and 0% by the time it ends.
--
--     SELECT toYear(time) AS y,
--            round(avgIf(value, series = 'COAL') / 1000, 2) AS coal_gw,
--            round(avgIf(value, series = 'WIND') / 1000, 2) AS wind_gw,
--            round(avgIf(value, series = 'CARBON_INTENSITY')) AS g_co2_per_kwh
--     FROM datasets.neso_generation_mix GROUP BY y ORDER BY y
--
-- THREE KINDS IN ONE COLUMN, and the `kind` column is what keeps them apart. 'fuel' is a
-- generating technology; 'total' is one of the source's own aggregates (GENERATION, FOSSIL,
-- RENEWABLE, LOW_CARBON, ZERO_CARBON), each of which is a sum of the fuels beside it; 'intensity'
-- is CARBON_INTENSITY, which is not megawatts at all. Summing this column without filtering on
-- kind counts the same megawatt three times and then adds a number of grams to it - the same trap
-- `scope` guards in eia930 and energy_charts.
--
-- The source also publishes a percentage for every series. Those are dropped: they are the series
-- beside them divided by GENERATION, exactly, and a third unit in the same column buys nothing
-- that `value / (SELECT value ... WHERE series = 'GENERATION')` does not.
ATTACH TABLE datasets.neso_generation_mix UUID '0ec2e376-8a4d-5f55-9e75-af77fba7c6b1'
(
    time DateTime,                              -- start of the half hour, UTC
    -- GAS, COAL, NUCLEAR, WIND, WIND_EMB, HYDRO, IMPORTS, BIOMASS, OTHER, SOLAR, STORAGE,
    -- the five aggregates, and CARBON_INTENSITY.
    series LowCardinality(String),
    kind LowCardinality(String),                -- 'fuel', 'total' or 'intensity'
    unit LowCardinality(String),                -- 'MW', or 'gCO2/kWh' for the intensity
    value Float32
)
ENGINE = MergeTree
-- No PARTITION BY. Every partition is a separate set of objects to create, merge and delete on a
-- disk that manages a few object operations a second, and parts never merge across a partition
-- boundary - so the column that would have been the partition key goes at the front of the sort
-- key instead, where it prunes just as well and costs nothing.
PARTITION BY tuple()
ORDER BY (kind, series, time)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
