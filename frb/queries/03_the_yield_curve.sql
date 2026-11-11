-- The yield curve, and every inversion since 1976.
--
-- The ten-year Treasury yield minus the two-year is the most watched single number in
-- macroeconomics: it has been negative before every US recession since 1970 and the lead time is
-- about a year. Both legs are daily constant-maturity series from H.15.
--
-- The join is on `date` with both series in the same table, which is the normal shape of a
-- question here. A day where either leg is missing drops out, which is what the INNER JOIN and
-- the NULL filters are for - a holiday has a row with status 'ND'.
SELECT
    toStartOfMonth(t.date) AS month,
    round(avg(t.value), 2) AS ten_year,
    round(avg(w.value), 2) AS two_year,
    round(avg(t.value - w.value), 2) AS spread,
    if(avg(t.value - w.value) < 0, 'inverted', '') AS note
FROM frb_observations AS t
INNER JOIN frb_observations AS w ON w.date = t.date AND w.series = 'RIFLGFCY02_N.B'
WHERE t.series = 'RIFLGFCY10_N.B' AND t.value IS NOT NULL AND w.value IS NOT NULL
GROUP BY month
HAVING spread < 0
ORDER BY month;
