-- Do producer prices lead consumer prices? The cross-correlation at every lag, from the two
-- indexes BLS publishes.
--
-- The folk claim is that the PPI moves first and the CPI follows a few months later, because
-- what a factory charges becomes what a shop charges. `WPUFD4` is the producer price index for
-- final demand - which only starts in November 2009 - and `CUUR0000SA0` the all-items CPI, both
-- monthly and not seasonally adjusted. This correlates their month-on-month changes at lags of
-- nought to twelve months.
--
-- Two things here are the point of the example. The series are collected into arrays and sliced
-- against each other, because a join whose condition depends on an arrayJoin'd column is
-- evaluated once with whatever lag came first and quietly returns the same number thirteen
-- times. And `change IS NOT NULL` is not tidying: `value` is Nullable, so `change` is, and
-- groupArray drops NULLs - one missing month on one side and the two arrays are different
-- lengths, which is at best an error and at worst a silent misalignment of everything after it.
--
-- The answer, on data from November 2009 to September 2026, is that it does not lead at all.
-- The correlation is 0.785 at lag nought and falls away immediately - 0.43 after one month,
-- 0.25 after two, noise after that, with a small bump at twelve months that is the seasonality
-- neither series has had removed. Producer and consumer prices move in the same month, which is
-- what you would expect if both are responding to the same energy prices rather than one
-- feeding into the other. Read the peak as co-movement, not as causation.
WITH
    monthly AS (
        SELECT p.date AS date, p.change AS ppi, c.change AS cpi
        FROM (
            SELECT date, value / any(value) OVER (ORDER BY date ASC ROWS BETWEEN 1 PRECEDING AND 1 PRECEDING) - 1 AS change
            FROM bls_observations WHERE series_id = 'WPUFD4' AND date IS NOT NULL
        ) AS p
        INNER JOIN (
            SELECT date, value / any(value) OVER (ORDER BY date ASC ROWS BETWEEN 1 PRECEDING AND 1 PRECEDING) - 1 AS change
            FROM bls_observations WHERE series_id = 'CUUR0000SA0' AND date IS NOT NULL
        ) AS c ON c.date = p.date
        WHERE p.change IS NOT NULL AND c.change IS NOT NULL
    ),
    (SELECT groupArray(ppi) FROM (SELECT ppi FROM monthly ORDER BY date)) AS ppi_series,
    (SELECT groupArray(cpi) FROM (SELECT cpi FROM monthly ORDER BY date)) AS cpi_series,
    least(length(ppi_series), length(cpi_series)) AS n
SELECT
    lag AS months_ppi_leads,
    round(arrayReduce('corr',
        arraySlice(ppi_series, 1, n - lag),
        arraySlice(cpi_series, 1 + lag, n - lag)), 3) AS correlation
FROM (SELECT arrayJoin(range(0, 13)) AS lag)
ORDER BY lag;
