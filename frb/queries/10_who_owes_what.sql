-- The financial accounts: which sector of the American economy owns what, and owes what.
--
-- Z.1 is the double-entry balance sheet of the whole country - every sector's assets and
-- liabilities, consistent with each other, quarterly since 1945. It is 41,716 series and the
-- hard part is finding the one you want; `long_name` begins with the sector, so a prefix search
-- is the way in.
--
-- The `unit_mult` of '1000000' means these are millions of dollars. The three series here are
-- household net worth, which reached $195.9 trillion in 2025; federal government liabilities,
-- $37.2 trillion; and the debt securities of nonfinancial corporations, $9.2 trillion.
SELECT
    s.long_name AS what,
    toStartOfYear(o.date) AS year,
    round(max(o.value) * toFloat64(any(s.unit_mult)) / 1e12, 1) AS usd_trillions
FROM frb_observations AS o
INNER JOIN frb_series AS s ON s.release = o.release AND s.series = o.series
WHERE o.series IN ('FL152090005.Q', 'FL104122005.Q', 'FL314190005.Q') AND o.value IS NOT NULL
  AND o.date >= '2000-01-01'
GROUP BY what, year
ORDER BY what, year
FORMAT Chart
SETTINGS chart_x = 'year', chart_series = 'what';
