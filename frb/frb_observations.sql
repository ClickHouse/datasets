-- Every number the Federal Reserve Board publishes through its Data Download Program.
--
-- The federal funds rate daily since July 1954, the Treasury yield curve, industrial production
-- monthly since 1919, the Fed's own balance sheet weekly, the financial accounts of the United
-- States quarterly since 1945, bank credit, consumer credit, exchange rates, and the senior loan
-- officer survey. Eighteen statistical releases, 15 million observations, public domain.
--
--     -- The federal funds effective rate, daily, since 1954.
--     SELECT date, value FROM datasets.frb_observations
--     WHERE series = 'RIFSPFF_N.B' ORDER BY date
--
-- `value` is NULL when `status` is not 'A', and that is the one thing to know about this source.
-- The Board writes a sentinel into the value where it has no figure, and the sentinel is -9999
-- in most releases and **-999999 in H.4.1** - a difference that no numeric filter catches by
-- accident, and that as an interest rate is not an outlier an eye would notice in an average.
-- 1.22 million of the 15.1 million rows are sentinels, every one of them carrying a status of
-- 'NA', 'ND' or 'NC'. The rule here is about the status rather than the number, so the
-- forty-nine rows that really do hold -9999 with a normal status - in the financial accounts
-- that is minus $9,999 million - are kept.
--
-- `date` is the **last day of the period**, not the first. A monthly observation of January 1919
-- is dated 1919-01-31, a quarterly one of 2003Q3 is 2003-09-30, an annual one is 31 December.
-- This is the opposite convention from the [`bls`](../bls/) dataset in the same collection, and
-- joining the two on date without accounting for it silently matches nothing.
ATTACH TABLE datasets.frb_observations UUID 'c12e0d46-7215-5941-80a1-673468da2f9e'
(
    -- The release: 'H15' selected interest rates, 'Z1' financial accounts, 'G17' industrial
    -- production, 'H41' the Fed's balance sheet, 'H8' bank assets and liabilities. Joins
    -- frb_releases.
    release LowCardinality(String),
    -- The Board's series name, unique within the collection: 'RIFSPFF_N.B' is the federal funds
    -- effective rate, business-day frequency. The suffix after the dot is the frequency.
    -- Joins frb_series.
    series String,
    date Date32,                                -- Date32: the financial accounts start in 1945
    value Nullable(Float64),
    -- 'A' normal, 'NA' not available, 'ND' no data, 'NC' not calculated. Resolves in frb_codes
    -- under codelist 'CL_OBS_STATUS'. Only 'A' rows have a value.
    status LowCardinality(String)
)
ENGINE = MergeTree
-- No PARTITION BY, as everywhere in this collection. Release first so a question about one
-- release reads only its own blocks, then the series, then time within the series.
ORDER BY (release, series, date)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
