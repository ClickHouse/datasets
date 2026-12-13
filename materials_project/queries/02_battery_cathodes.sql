-- The most energetic lithium-ion cathode candidates: insertion electrodes ranked by specific energy,
-- keeping those whose charged and discharged ends are both close to stable and which swell by less
-- than 10%. Olivine LiFePO4, the cathode in most electric buses, delivers about 590 Wh/kg here.
SELECT
    battery_formula,
    round(average_voltage, 2) AS volts,
    round(capacity_grav) AS mah_per_g,
    round(energy_grav) AS wh_per_kg,
    round(100 * max_delta_volume, 1) AS pct_volume_change,
    num_steps,
    id_discharge
FROM datasets.materials_project_insertion_electrodes
WHERE working_ion = 'Li'
  AND stability_charge < 0.05 AND stability_discharge < 0.05
  AND max_delta_volume < 0.10
  AND average_voltage BETWEEN 2.5 AND 4.8
ORDER BY energy_grav DESC
LIMIT 1000;
