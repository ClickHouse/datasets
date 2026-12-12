-- Joining the Fed to the BLS, and the date convention that makes it silently return nothing.
--
-- The two halves of the open replacement for FRED are in this collection: [`bls`](../bls/) has
-- prices and employment, this has rates and money. Putting them in one query is the point of
-- having both - here, the policy rate against the inflation it is set in response to.
--
-- They date a month differently. The BLS dates a monthly observation on the **first** of the
-- month, the Board on the **last**. `toStartOfMonth` on both sides is the fix; joining on `date`
-- directly returns an empty result, with no error and nothing to suggest why.
SELECT
    f.month AS month,
    round(f.fed_funds, 2) AS fed_funds_pct,
    round(b.cpi_yoy, 1) AS cpi_yoy_pct,
    round(f.fed_funds - b.cpi_yoy, 2) AS real_rate_pct
FROM
(
    SELECT toStartOfMonth(date) AS month, avg(value) AS fed_funds
    FROM frb_observations WHERE series = 'RIFSPFF_N.B' AND value IS NOT NULL
    GROUP BY month
) AS f
INNER JOIN
(
    SELECT toStartOfMonth(date) AS month,
           (value / any(value) OVER (ORDER BY date ASC ROWS BETWEEN 12 PRECEDING AND 12 PRECEDING) - 1) * 100 AS cpi_yoy
    FROM bls_observations
    WHERE series_id = 'CUUR0000SA0' AND date IS NOT NULL
) AS b ON b.month = f.month
WHERE f.month >= '2015-01-01' AND b.cpi_yoy IS NOT NULL
ORDER BY month
FORMAT Chart;
