-- Voyager 1 leaving, in astronomical units, one row per year. It crossed the heliopause in 2012 at
-- about 121 au and has not slowed down in any way you can see here.
SELECT
    toYear(time) AS year,
    round(avg(sqrt(x*x + y*y + z*z)) / 1.495978707e8, 2) AS distance_au,
    round(avg(sqrt(vx*vx + vy*vy + vz*vz)), 2) AS speed_km_s,
    bar(avg(sqrt(x*x + y*y + z*z)) / 1.495978707e8, 0, 200, 50) AS chart
FROM jpl_horizons_vectors WHERE spkid = -31
GROUP BY year ORDER BY year;
