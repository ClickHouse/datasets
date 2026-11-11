-- What each NIPA series measures.
--
--     SELECT series, label, metric, calculation FROM datasets.bea_series
--     WHERE label ILIKE 'gross domestic product'
--
-- `metric` and `calculation` are the two halves of "what kind of number is this". The same
-- quantity appears as Current Dollars, Chained Dollars, a Fisher Price Index and a contribution
-- to percent change, each as its own series with its own code, and `calculation` says whether
-- the series is a level or already a percent change. Adding a level to a percent change is the
-- easy mistake and nothing in the value stops you.
--
-- `default_scale` is a power of ten: -6 means BEA's own tables print this in millions, -9 in
-- billions. It is presentation, not storage - the values here are as published.
ATTACH TABLE datasets.bea_series UUID '849a4bf1-0a6b-54b8-b20d-328441f9bda8'
(
    series String,                              -- joins bea_observations and bea_table_lines
    label String,                               -- 'Gross domestic product'
    metric LowCardinality(String),              -- 'Current Dollars', 'Chained Dollars', ...
    calculation LowCardinality(String),         -- 'Level', 'Percent change, annual rate', ...
    default_scale Int8,
    -- The series this one is a component of - empty where BEA writes 'NONE'. Usually one, but
    -- 332 of the 10,750 have several, pipe-separated in the source, because a component can roll
    -- up into more than one aggregate: 'A014RC|A015RC' and so on. An array, therefore, and the
    -- NIPA hierarchy is a directed graph rather than a tree.
    --
    -- Thirty-one of these references dangle. 'A2099C', 'W380RC' and about twenty more are named
    -- as somebody's parent and never described by BEA, so following the hierarchy upwards can
    -- run off the end of it. Check before you recurse.
    parents Array(String)
)
ENGINE = MergeTree
ORDER BY series
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
