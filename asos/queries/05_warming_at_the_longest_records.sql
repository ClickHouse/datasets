-- Mean temperature by decade at the fields that have reported continuously since the 1950s.
--
-- An airfield is not a climate station: the instruments moved, the runways grew, the city
-- came out to meet it. This is what the aviation record says, not a homogenised series - for
-- that, see [noaa](../noaa/), which is GHCN-Daily and adjusted for exactly these breaks.
SELECT intDiv(toYear(o.valid), 10) * 10 AS decade,
       count(DISTINCT o.station) AS stations,
       round(avg(o.tmpc), 2) AS mean_c
FROM asos_observations AS o
WHERE o.tmpc IS NOT NULL
  AND o.station IN (
      SELECT station FROM asos_observations
      WHERE tmpc IS NOT NULL
      GROUP BY station
      HAVING min(valid) < '1955-01-01' AND max(valid) > '2020-01-01' AND count() > 500000
  )
GROUP BY decade
ORDER BY decade;
