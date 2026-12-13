-- Does the integration hold together? Recompute the energy at every sample and compare it with
-- the energy of the initial condition.
--
-- This is the same quantity as `energy_drift` in three_body_orbits, except that it is computed
-- in SQL from the stored trajectory rather than taken on trust from the integrator - so it
-- also checks that the trajectory was stored correctly. G = 1, so the energy is the kinetic
-- term minus the sum of m_i·m_j / r_ij over the three pairs, and for an exact solution it
-- would not move at all.
--
-- The pivot from three rows a step to one is `anyIf(x, body = 1)`: with exactly one row per
-- body per step, `any` of the single matching row is that row.
WITH 1 AS target
SELECT step,
       round(ke - pe, 15) AS energy,
       round(abs((ke - pe) - first_value(ke - pe) OVER (ORDER BY step)), 15) AS drift
FROM (
    SELECT step,
           ke,
           m1 * m2 / r12 + m1 * m3 / r13 + m2 * m3 / r23 AS pe
    FROM (
        SELECT t.step AS step,
               sum(0.5 * m * (vx * vx + vy * vy + vz * vz)) AS ke,
               anyIf(m, body = 1) AS m1, anyIf(m, body = 2) AS m2, anyIf(m, body = 3) AS m3,
               sqrt(pow(anyIf(x, body = 1) - anyIf(x, body = 2), 2)
                  + pow(anyIf(y, body = 1) - anyIf(y, body = 2), 2)
                  + pow(anyIf(z, body = 1) - anyIf(z, body = 2), 2)) AS r12,
               sqrt(pow(anyIf(x, body = 1) - anyIf(x, body = 3), 2)
                  + pow(anyIf(y, body = 1) - anyIf(y, body = 3), 2)
                  + pow(anyIf(z, body = 1) - anyIf(z, body = 3), 2)) AS r13,
               sqrt(pow(anyIf(x, body = 2) - anyIf(x, body = 3), 2)
                  + pow(anyIf(y, body = 2) - anyIf(y, body = 3), 2)
                  + pow(anyIf(z, body = 2) - anyIf(z, body = 3), 2)) AS r23
        FROM (
            SELECT t.*, if(body = 1, o.m1, if(body = 2, o.m2, o.m3)) AS m
            FROM three_body_trajectories AS t
            INNER JOIN three_body_orbits AS o ON o.orbit_id = t.orbit_id
            WHERE t.orbit_id = target
        ) AS t
        GROUP BY step
    )
)
ORDER BY step
LIMIT 1000;
