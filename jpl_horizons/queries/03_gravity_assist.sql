-- A gravity assist, seen as the only thing it looks like from outside: a step change in speed with
-- no propulsion. The biggest one-day speed changes in each spacecraft's record are its encounters.
SELECT
    s.name, toDate(v.time) AS day,
    round(v.speed, 2) AS speed_km_s,
    round(v.speed - v.prev_speed, 2) AS change_km_s,
    round(sqrt(v.x*v.x + v.y*v.y + v.z*v.z) / 1.495978707e8, 2) AS distance_au
FROM (
    SELECT spkid, time, x, y, z,
           sqrt(vx*vx + vy*vy + vz*vz) AS speed,
           any(sqrt(vx*vx + vy*vy + vz*vz)) OVER (PARTITION BY spkid ORDER BY time
                                                  ROWS BETWEEN 1 PRECEDING AND 1 PRECEDING) AS prev_speed
    FROM jpl_horizons_vectors
) AS v
INNER JOIN jpl_horizons_spacecraft AS s USING (spkid)
WHERE v.prev_speed > 0
ORDER BY abs(v.speed - v.prev_speed) DESC LIMIT 1000;
