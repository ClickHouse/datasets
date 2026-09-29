-- Everything with a position in the last week, ordered by how far out it is right now.
SELECT
    s.name,
    round(sqrt(v.x*v.x + v.y*v.y + v.z*v.z) / 1.495978707e8, 3) AS distance_au,
    round(sqrt(v.vx*v.vx + v.vy*v.vy + v.vz*v.vz), 2) AS speed_km_s,
    toDate(v.time) AS as_of,
    toDate(s.ephem_stop) AS horizons_goes_to
FROM jpl_horizons_vectors AS v
INNER JOIN jpl_horizons_spacecraft AS s USING (spkid)
WHERE v.time > now() - INTERVAL 7 DAY
  AND v.time = (SELECT max(time) FROM jpl_horizons_vectors WHERE spkid = v.spkid)
ORDER BY distance_au DESC;
