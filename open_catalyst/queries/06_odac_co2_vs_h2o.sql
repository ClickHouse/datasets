-- Direct air capture: does a MOF bind CO2 or water more strongly?
--
-- ODAC23's energies are already adsorption energies (the empty MOF and the gas subtracted), so
-- the last frame of each relaxation gives the binding energy directly. Water outcompeting CO2 is
-- the central problem of sorbent design for air capture, and this is the dataset's view of it.
SELECT
    multiIf(info['nco2'] = '1' AND info['nh2o'] = '0', 'CO2',
            info['nco2'] = '0' AND info['nh2o'] = '1', 'H2O',
            info['nco2'] = '1' AND info['nh2o'] = '1', 'CO2 + H2O',
            concat(info['nco2'], ' CO2 + ', info['nh2o'], ' H2O')) AS guest,
    count() AS relaxations,
    round(quantile(0.5)(final_energy), 3) AS median_adsorption_ev,
    round(quantile(0.1)(final_energy), 3) AS p10_ev,
    round(100 * countIf(final_energy < -0.5) / count(), 1) AS pct_stronger_than_half_an_ev
FROM
(
    SELECT system_id, argMax(energy, frame) AS final_energy, argMax(info, frame) AS info
    FROM open_catalyst_frames
    WHERE project = 'ODAC23'
    GROUP BY system_id
)
GROUP BY guest
ORDER BY relaxations DESC;
