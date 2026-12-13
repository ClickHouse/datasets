-- Where the stable orbits live in mass space.
--
-- The 135,445-orbit family was found by continuation: take a known orbit, change one mass by a
-- thousandth, solve again, repeat. The result is a dense sheet over the (m1, m2) plane with
-- m3 = 1, and stability is not scattered through it at random - it comes in bands.
SELECT round(m1, 1) AS m1,
       round(m2, 1) AS m2,
       count() AS orbits,
       round(100 * countIf(stability = 'S') / count(), 1) AS pct_stable
FROM three_body_orbits
WHERE family = 'non_hierarchical'
GROUP BY m1, m2
HAVING orbits > 50
ORDER BY pct_stable DESC, orbits DESC
LIMIT 1000;
