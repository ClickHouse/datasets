-- Gaia's own exoplanet candidates: planets found by the wobble they give their star's position,
-- the first list of its kind. Joined to the main catalogue for how bright and how far each host is.
SELECT
    c.gaia_candidate_id,
    c.gaia_confirmed_id,
    c.known_system,
    c.solution_type,
    round(s.phot_g_mean_mag, 2) AS g_mag,
    round(1000 / s.parallax, 1) AS distance_pc
FROM dr4_gaia_exoplanet_candidates AS c
LEFT JOIN dr4_gaia_source AS s ON s.source_id = c.source_id
ORDER BY distance_pc
LIMIT 1000;
