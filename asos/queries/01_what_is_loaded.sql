-- The archive by decade: how the network grew, and what it was measuring.
--
-- The jump in the 1990s is the ASOS programme itself - automated stations replacing human
-- observers at hundreds of fields at once - and it is also when the hourly cadence becomes
-- a sub-hourly one, which is why observations per station rises faster than station count.
SELECT intDiv(toYear(valid), 10) * 10 AS decade,
       count() AS observations,
       uniqExact(station) AS stations,
       round(count() / uniqExact(station)) AS per_station,
       round(100.0 * countIf(tmpc IS NOT NULL) / count(), 1) AS pct_with_temp,
       round(100.0 * countIf(gust IS NOT NULL) / count(), 1) AS pct_with_gust
FROM asos_observations
GROUP BY decade
ORDER BY decade;
