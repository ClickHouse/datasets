-- What a dollar bought, in every currency the Board quotes, then and now.
--
-- H.10 is the daily noon buying rate in New York, back to 1971 for the currencies that existed
-- then. The series are quoted in two directions and the unit says which - some are foreign
-- currency per dollar, some dollars per foreign currency - so compare a currency against itself
-- over time rather than one against another without reading `unit`.
SELECT
    s.long_name AS currency,
    s.unit,
    round(argMinIf(o.value, o.date, o.value IS NOT NULL), 4) AS first_rate,
    min(o.date) AS first_date,
    round(argMaxIf(o.value, o.date, o.value IS NOT NULL), 4) AS last_rate,
    max(o.date) AS last_date
FROM frb_observations AS o
INNER JOIN frb_series AS s ON s.release = o.release AND s.series = o.series
WHERE o.release = 'H10' AND s.freq = '9' AND o.value IS NOT NULL
GROUP BY currency, s.unit
ORDER BY currency;
