-- The Federal Reserve's own balance sheet, weekly, through three rounds of quantitative easing.
--
-- H.4.1 is published every Thursday and is the most direct measure of what the central bank is
-- doing: total factors supplying reserve funds went from $0.9 trillion in 2008 to $4.5 trillion
-- by 2015, to $8.9 trillion in 2022, and has been shrinking since.
--
-- `unit_mult` is why the division is there. A Currency series in this release is in millions, and
-- the multiplier is a property of the series rather than of the number - this is the release
-- where forgetting it is a factor of a million.
SELECT
    toStartOfYear(o.date) AS year,
    round(max(o.value) * toFloat64(any(s.unit_mult)) / 1e12, 2) AS peak_usd_trillions
FROM frb_observations AS o
INNER JOIN frb_series AS s ON s.release = o.release AND s.series = o.series
WHERE o.series = 'RESH4S_N.WW' AND o.value IS NOT NULL
GROUP BY year
ORDER BY year;
