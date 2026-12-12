-- Altitude is where the congestion is. Mean motion gives the orbital period, and the period gives
-- the semi-major axis by Kepler's third law; subtract the Earth's radius for an altitude.
SELECT
    intDiv(toUInt32(pow(398600.4418 / pow(mean_motion * 2 * pi() / 86400, 2), 1.0/3) - 6378), 50) * 50 AS altitude_km,
    count() AS objects
FROM (SELECT argMax(mean_motion, epoch) AS mean_motion FROM celestrak_gp FINAL GROUP BY norad_cat_id)
WHERE mean_motion > 1
GROUP BY altitude_km HAVING altitude_km BETWEEN 0 AND 2000
ORDER BY altitude_km
FORMAT Chart
SETTINGS chart_type = 'bar';
