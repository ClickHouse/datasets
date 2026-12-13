-- The potentially hazardous asteroids, by how close their orbit comes to ours. MOID is the minimum
-- distance between the two orbits as curves - not a prediction of an encounter, but the floor under
-- every encounter this object can ever have.
SELECT
    full_name, class, diameter AS diameter_km, h AS abs_magnitude,
    round(moid, 5) AS moid_au, round(moid * 149597870.7 / 384400, 1) AS moid_in_lunar_distances,
    round(per / 365.25, 2) AS period_years
FROM jpl_sbdb_bodies WHERE pha ORDER BY moid LIMIT 1000;
