-- What every PUMS code means. SCHL = '22' is a master's degree; MAR = '3' is widowed.
--
-- This is the table that makes the microdata readable. PUMS stores almost everything as an opaque
-- one- or two-character code, and the meanings change: the occupation and industry code lists are
-- revised every few years, and RELP's categories are not RELSHIPP's.
--
--     -- Educational attainment of the working-age population, in words.
--     SELECT l.label AS education, sum(p.PWGTP) AS people
--     FROM datasets.acs_pums_person p
--     INNER JOIN datasets.acs_pums_labels l
--         ON l.vintage = p.vintage AND l.name = 'SCHL' AND l.lo = p.SCHL
--     WHERE p.vintage = 2024 AND p.period = '1-Year' AND p.AGEP BETWEEN 25 AND 64
--     GROUP BY education ORDER BY people DESC
--
-- RANGES ARE NOT ENUMERATIONS. The Bureau uses the same VAL rows for both: a coded variable has
-- one row per value with lo = hi, while a continuous one like income has a single row covering
-- its whole range. `is_range` says which, so a join on lo = value does not silently match a
-- bucket boundary and call it a category.
ATTACH TABLE datasets.acs_pums_labels UUID '2d557f02-20ca-5f4c-9baa-2c77711081da'
(
    vintage UInt16,
    period LowCardinality(String),
    record_type LowCardinality(String),
    name LowCardinality(String),
    lo String,                                  -- the code, or the low end of a range
    hi String,                                  -- the same code, or the high end of a range
    is_range UInt8,                             -- 1 when lo != hi, i.e. this is a span not a category
    label String,
    checked_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(checked_at)
ORDER BY (vintage, period, record_type, name, lo)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
