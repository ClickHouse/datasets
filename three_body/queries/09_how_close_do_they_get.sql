-- The near misses. Which published orbits come closest to a two-body collision?
--
-- Every orbit here is collisionless by construction - that is what makes the free group word
-- well defined - but some pass very close indeed, and those are the ones that are hard to
-- integrate and hard to trust. Scanning 455 million trajectory points for the minimum pairwise
-- separation is the one query in this dataset that is actually a lot of work.
--
-- The separation is scaled by |E| so orbits of different size can be compared: the equations
-- are invariant under a rescaling that changes lengths and energies together.
SELECT o.family AS family,
       o.orbit AS orbit,
       round(o.period, 3) AS T,
       o.stability AS stability,
       round(d.closest, 8) AS closest_approach,
       o.energy_drift AS energy_drift
FROM (
    SELECT orbit_id, min(sep) AS closest
    FROM (
        SELECT orbit_id, step,
               least(
                   sqrt(pow(anyIf(x, body = 1) - anyIf(x, body = 2), 2)
                      + pow(anyIf(y, body = 1) - anyIf(y, body = 2), 2)
                      + pow(anyIf(z, body = 1) - anyIf(z, body = 2), 2)),
                   least(
                   sqrt(pow(anyIf(x, body = 1) - anyIf(x, body = 3), 2)
                      + pow(anyIf(y, body = 1) - anyIf(y, body = 3), 2)
                      + pow(anyIf(z, body = 1) - anyIf(z, body = 3), 2)),
                   sqrt(pow(anyIf(x, body = 2) - anyIf(x, body = 3), 2)
                      + pow(anyIf(y, body = 2) - anyIf(y, body = 3), 2)
                      + pow(anyIf(z, body = 2) - anyIf(z, body = 3), 2)))) AS sep
        FROM three_body_trajectories
        WHERE orbit_id <= 2360
        GROUP BY orbit_id, step
    )
    GROUP BY orbit_id
) AS d
INNER JOIN three_body_orbits AS o ON o.orbit_id = d.orbit_id
ORDER BY closest_approach ASC
LIMIT 1000;
