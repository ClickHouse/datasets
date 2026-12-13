-- How far each spacecraft ever got from the solar system barycentre, and how fast it was going at
-- its quickest. The top of this list is the Pioneers and Voyagers; the bottom is everything that
-- stayed near the Earth.
SELECT
    s.name,
    round(max(sqrt(v.x*v.x + v.y*v.y + v.z*v.z)) / 1.495978707e8, 3) AS furthest_au,
    round(max(sqrt(v.vx*v.vx + v.vy*v.vy + v.vz*v.vz)), 1) AS fastest_km_s,
    toDate(min(v.time)) AS first_day,
    toDate(max(v.time)) AS last_day,
    count() AS days
FROM jpl_horizons_vectors AS v
INNER JOIN jpl_horizons_spacecraft AS s USING (spkid)
GROUP BY s.name ORDER BY furthest_au DESC LIMIT 1000;
