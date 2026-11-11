-- The standard errors, and everything else BLS publishes *about* an observation.
--
-- Twelve of the sixty-six surveys ship an `<survey>.aspect` file beside their data, and despite
-- sitting among the little code-mapping files it has the shape of the data: a series, a year, a
-- period, and then a letter saying what kind of number this is and the number itself. 'E' is the
-- estimate's standard error, 'ES' the same thing when it was suppressed, 'M1' a seasonal factor,
-- 'H1' the month a seasonal adjustment was made in. Twenty million rows across the Consumer
-- Expenditure Survey, the American Time Use Survey, the CPI, the employment cost index and the
-- benefits surveys.
--
--     -- How precise is a time-use estimate? The estimate and its standard error, side by side.
--     SELECT o.value AS minutes_per_day, toFloat64OrNull(a.value) AS standard_error
--     FROM datasets.bls_observations AS o
--     INNER JOIN datasets.bls_aspects AS a
--         ON a.series_id = o.series_id AND a.year = o.year AND a.period = o.period
--     WHERE o.series_id = 'TUU10101AA01000001' AND a.aspect = 'E'
--
-- This is the only part of the archive that says how much to trust a number, and it is the
-- reason the ATUS and the Consumer Expenditure Survey are usable at all: their cells are small
-- samples and the point estimate on its own invites conclusions the interval does not support.
--
-- `value` is a String, not a number, because it is not always one. The CPI's 'H1' aspect holds
-- things like 'S-Jan. 2012'. Cast the numeric aspects yourself; `toFloat64OrNull` returns NULL
-- on the rest, and '-' means suppressed here as it does everywhere else in this dataset.
ATTACH TABLE datasets.bls_aspects UUID 'f563fd16-cd9f-537f-b48f-71e0a8160b31'
(
    survey LowCardinality(String),
    series_id String,                           -- joins bls_observations and bls_series
    year UInt16,
    period LowCardinality(String),
    -- 'E' standard error, 'ES' standard error of a suppressed estimate, 'M1'/'M2' seasonal
    -- factors, 'H1' the adjustment vintage. The letters are the survey's own and the survey's
    -- documentation is the only place they are defined; there is no mapping file for them.
    aspect LowCardinality(String),
    value String,
    footnotes LowCardinality(String)
)
ENGINE = ReplacingMergeTree
ORDER BY (survey, series_id, year, period, aspect)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
