-- Every number the Bureau of Labor Statistics publishes as a time series.
--
-- The Consumer Price Index, payroll employment, the unemployment rate, average hourly earnings,
-- job openings, producer prices, productivity, the employment cost index, average prices for 200
-- grocery items, and about sixty other surveys - roughly 850 million observations of 10 million
-- series, from 1913 to last month. This is the source behind most of the United States' headline
-- economic statistics, and it is in the public domain.
--
--     -- CPI for all urban consumers, seasonally adjusted, the headline index.
--     SELECT date, value FROM datasets.bls_observations
--     WHERE series_id = 'CUSR0000SA0' AND date IS NOT NULL ORDER BY date
--
-- Three things about this table will change your answer if you miss them.
--
-- `date IS NOT NULL`, every time. The annual average is stored as a thirteenth month: `period`
-- is 'M13' for a yearly figure in a monthly survey, 'Q05' in a quarterly one, 'S03' in a
-- semi-annual one. Those rows sit beside the twelve months in the same series and a query that
-- does not exclude them counts the year twice - once month by month and once again as the
-- average. `date` is NULL for exactly those aggregate periods and set for every period that is
-- really a span of time, so filtering on it is the short way to say "observations, not totals".
-- Genuinely annual surveys use period 'A01' and do get a date, on 1 January, because for them
-- the year is the observation rather than a summary of one.
--
-- Sixteen series break that, and they are worth knowing about if you work on the household
-- survey. LNU00049790, LNU00049864 and fourteen relatives carry monthly data from 2000 and also
-- seven A01 rows between 2006 and 2012, so for those seven years `date IS NOT NULL` returns both
-- the twelve months and the year. It is 112 rows out of 481 million, it is how BLS publishes
-- them, and the monitor asserts the list has not grown.
--
-- Date32, not Date, because the CPI starts in 1913 and Date starts in 1970 - it does not fail on
-- an earlier date, it clamps it, so the whole half-century before 1970 would quietly pile up on
-- 1970-01-01.
--
-- A value can be missing, and missing is not zero. `value` is NULL where the source writes '-',
-- which means the figure was suppressed for confidentiality, not collected, or not applicable -
-- 2,753 times in the current CPI file alone and far more often in the injury and wage surveys,
-- where small cells are withheld to protect employers. Reading the column with a function that
-- turns an unparseable string into 0.0 produces a plausible-looking series with zeros where the
-- data is absent, which is worse than an error.
--
-- The same observation is published in more than one file. Most surveys ship both a
-- `.data.0.Current` file, holding recent years for every series, and a set of `.data.N.<subject>`
-- files holding the whole history split by subject - and the two overlap. The loader deduplicates
-- on (series_id, year, period) and the monitor asserts that the duplicates really were identical,
-- so a row here is one observation. A loader that concatenates the files gets the recent past
-- twice.
ATTACH TABLE datasets.bls_observations UUID '5bb457ee-60eb-5911-8c29-d86e8df3801c'
(
    -- The two-letter survey code: 'cu' is the CPI, 'ce' payroll employment, 'la' local
    -- unemployment, 'jt' JOLTS, 'wp' producer prices. Joins bls_surveys, and is the first two
    -- characters of every series_id in it. Here as a column because it is how you ask for a
    -- survey without knowing its series-id prefix, and because it sorts the table into
    -- survey-sized blocks that prune in one go.
    survey LowCardinality(String),
    -- The BLS series identifier, unique across the whole bureau. It is a structured code rather
    -- than a name: 'CUSR0000SA0' is survey CU, seasonally adjusted (S), periodicity R, area 0000
    -- (U.S. city average), item SA0 (all items). bls_series decodes it into its parts and
    -- bls_codes names them.
    series_id String,
    year UInt16,
    -- 'M01'-'M12' months, 'M13' annual average, 'Q01'-'Q04' quarters, 'Q05' annual average,
    -- 'S01'-'S02' halves, 'S03' annual average, 'A01' annual. Keep this, not just `date`, when
    -- you need to know which of the two a row is.
    period LowCardinality(String),
    -- The first day of the span the observation covers, and NULL for the aggregate periods
    -- described above. This is the column to plot and to join on, and the column whose NULLs are
    -- load-bearing.
    date Nullable(Date32),
    -- Nullable, and the source writes '-' for the missing ones. The unit is a property of the
    -- series, not of the row: an index number, a count in thousands, a rate in percent and a
    -- dollar amount all arrive in this column. bls_series.title says which.
    value Nullable(Float64),
    -- Usually empty. A letter here points at bls_codes where dimension = 'footnote': 'R' revised,
    -- 'P' preliminary. Several codes can appear at once, separated by commas.
    footnotes LowCardinality(String)
)
-- ReplacingMergeTree, and not because anything here is ever updated. The source publishes the
-- same observation in two files - see above - and this key is what makes the second copy
-- disappear during the merge that compacts the staging table before the swap. After the load
-- there are no duplicate keys left, so nothing needs FINAL to read it; the monitor asserts that.
ENGINE = ReplacingMergeTree
-- No PARTITION BY - see the collection's other tables. The survey leads the sort key instead,
-- which prunes a question about one survey down to its own blocks; then the series, which is what
-- nearly every query filters on; then time within the series, which is how everyone reads it.
ORDER BY (survey, series_id, year, period)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
