-- Every statistic Eurostat publishes: the European statistical system in one table.
--
-- Eight thousand datasets covering national accounts, prices, employment, trade, energy,
-- agriculture, health, transport, education, migration, crime, research and the environment, for
-- the EU, its member states, the candidate countries, EFTA and a long tail of partners - the
-- European counterpart of [`bls`](../bls/), [`frb`](../frb/) and [`bea`](../bea/) put together.
--
--     -- Harmonised consumer price inflation, all items, every month since 1996.
--     SELECT date, value FROM datasets.eurostat_observations
--     WHERE dataset = 'PRC_HICP_MIDX' AND series = 'M,I05,CP00,DE' ORDER BY date
--
-- `series` is the composite key exactly as Eurostat writes it: the dimension values of the row,
-- comma-separated, in the order the dataset declares them. `eurostat_series.dims` takes it apart
-- into a map, which is how to filter on one dimension without knowing the order.
--
-- A dataset can mix frequencies. `AVIA_PAOC` publishes annual, quarterly and monthly columns in
-- one table, so `date` alone does not identify an observation - 1993, 1993-Q1 and 1993-01 all
-- start on the same day. `period_type` says which, and a query that does not filter on it will
-- count the year, its quarters and its months as four different observations and then add them
-- up.
--
-- Rows that say nothing are not stored. The source is a dense matrix with ':' wherever a figure
-- does not exist, and most cells of most datasets are ':'; a row is kept here only if it has a
-- value or a flag, so ':' with a 'c' (confidential) survives as the statement it is, and ':' on
-- its own does not become a row.
ATTACH TABLE datasets.eurostat_observations UUID 'ce84099d-3a76-5ec1-937e-18d8ddef8466'
(
    -- The dataset code, upper case: 'NAMA_10_GDP' national accounts, 'PRC_HICP_MIDX' the
    -- harmonised index of consumer prices. Joins eurostat_datasets.
    dataset LowCardinality(String),
    -- The dimension values of this row, comma-separated as published: 'A,CLV05_MEUR,B1G,AL'.
    -- Joins eurostat_series, where the same string is taken apart.
    series String,
    -- Eurostat's own period label: '2020', '2020-Q1', '2020-01', '2020-W01', '2020-S1'.
    period String,
    -- 'A' annual, 'S' semester, 'Q' quarter, 'M' month, 'W' week, 'D' day - derived from the
    -- shape of `period`, because a dataset can carry several at once.
    period_type LowCardinality(String),
    date Date32,                                -- the first day of the period
    -- NULL where Eurostat writes ':'. With a flag of 'c' that means confidential, with 'z' not
    -- applicable, and with nothing at all it means the figure does not exist - in which case
    -- there is no row here at all.
    value Nullable(Float64),
    -- Eurostat's observation flag, which resolves in eurostat_codes under dimension 'obs_flag':
    -- 'p' provisional, 'e' estimated, 'b' break in series, 'd' definition differs, 'u' low
    -- reliability, 'i' imputed, 'f' forecast, 'm' cannot exist, 'n' not significant - and the
    -- compositions of those, so 'bdep' is a real code and means all four at once.
    --
    -- A flag beginning '@' is from the confidentiality list instead: '@C' confidential, '@N' not
    -- for publication. Those 220 million rows have no value by definition, and are here because
    -- "withheld" is a statement about the world.
    --
    -- 'b' is the one to care about in anything computed across time: it says the series on
    -- either side of that point is not the same series.
    flags LowCardinality(String)
)
ENGINE = MergeTree
-- No PARTITION BY. The dataset leads the key, which prunes a question about one dataset to its
-- own blocks; then the series, which is what a query filters on; then time within it.
ORDER BY (dataset, series, date)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
