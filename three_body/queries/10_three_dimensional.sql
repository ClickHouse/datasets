-- The orbits that leave the plane.
--
-- Everything found before 2023 was planar: three bodies in a plane stay in it, so the search
-- could be two-dimensional. The 10,059 three-dimensional orbits and the 273 "piano trios" are
-- the newer result, and they are classified by a different invariant - the sequence of plane
-- crossings rather than a free group word.
--
-- `(12)^2` and the like are the reduced sequences. The shorter the reduction, the more regular
-- the orbit.
SELECT reduced_topological_sequence AS shape,
       count() AS orbits,
       countIf(stability = 'S') AS stable,
       round(min(period), 2) AS shortest,
       round(max(period), 2) AS longest,
       argMin(orbit, period) AS example
FROM three_body_orbits
WHERE family = 'three_d' AND reduced_topological_sequence != ''
GROUP BY shape
ORDER BY orbits DESC
LIMIT 1000;
