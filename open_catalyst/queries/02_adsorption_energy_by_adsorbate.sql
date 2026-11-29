-- How strongly each adsorbate binds: relaxed adsorption energies from the OC20 validation trajectories.
--
-- The last frame of a relaxation is the relaxed structure. Its total energy minus the system's
-- reference energy (clean slab plus gas-phase references, from the mapping files) is the
-- adsorption energy - the number catalyst screening is about. More negative binds harder.
-- Systems the mapping flags as anomalous (the adsorbate dissociated, desorbed, or the surface
-- reconstructed) are left out.
SELECT
    s.ads_symbols AS adsorbate,
    count() AS relaxations,
    round(quantile(0.5)(t.final_energy - s.reference_energy), 2) AS median_adsorption_ev,
    round(quantile(0.1)(t.final_energy - s.reference_energy), 2) AS p10_ev,
    round(quantile(0.9)(t.final_energy - s.reference_energy), 2) AS p90_ev
FROM
(
    SELECT system_id, argMax(energy, frame) AS final_energy
    FROM open_catalyst_frames
    WHERE project = 'OC20' AND source LIKE 'is2res_val_%_trajectories'
    GROUP BY system_id
) AS t
INNER JOIN open_catalyst_systems AS s ON s.project = 'OC20' AND s.system_id = t.system_id
WHERE s.anomaly = 0 AND s.reference_energy IS NOT NULL
GROUP BY adsorbate
HAVING relaxations >= 20
ORDER BY median_adsorption_ev;
