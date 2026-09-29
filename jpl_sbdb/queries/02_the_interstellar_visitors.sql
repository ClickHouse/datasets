-- The three bodies known to have come from outside the solar system. An eccentricity above 1 is a
-- hyperbolic orbit - unbound, passing through - but hundreds of Oort-cloud comets sit at e just
-- over 1.00 after a planetary nudge. Only these are far enough past it to have arrived that way.
-- Note SBDB files them under two classes: HYA for 'Oumuamua, which showed no tail, HYP for the
-- two that did.
SELECT full_name, class, round(e, 3) AS eccentricity, round(q, 3) AS perihelion_au,
       round(i, 1) AS inclination, first_obs, last_obs, n_obs_used
FROM jpl_sbdb_bodies
WHERE e > 1.15
ORDER BY e DESC;
