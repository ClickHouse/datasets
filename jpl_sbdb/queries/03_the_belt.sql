-- The main belt, by semi-major axis, with the Kirkwood gaps visible as the empty bins: orbits in
-- resonance with Jupiter get swept clear. The 3:1 gap sits at 2.50 au, the 5:2 at 2.82, the 2:1 at
-- 3.27 - each one a place where an asteroid cannot stay.
SELECT
    round(a, 2) AS semi_major_axis_au,
    count() AS asteroids,
    bar(count(), 0, 30000, 60) AS chart
FROM jpl_sbdb_bodies
WHERE class = 'MBA' AND a BETWEEN 2.0 AND 3.6
GROUP BY semi_major_axis_au ORDER BY semi_major_axis_au;
