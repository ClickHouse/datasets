-- Thermoelectric candidates: the largest computed power factors (Seebeck coefficient squared times
-- conductivity, BoltzTraP at 600 K and a carrier density of 10^20 per cm3) among semiconductors
-- with a negative formation energy, for n- and p-type doping alike.
SELECT
    jid,
    formula,
    spg_symbol,
    round(optb88vdw_bandgap, 2) AS gap_ev,
    round(n_seebeck) AS n_seebeck_uv_k,
    round(n_powerfact) AS n_power_factor,
    round(p_seebeck) AS p_seebeck_uv_k,
    round(p_powerfact) AS p_power_factor
FROM datasets.jarvis_dft
WHERE dataset = 'dft_3d' AND formation_energy_peratom < 0 AND optb88vdw_bandgap > 0.05
  AND greatest(n_powerfact, p_powerfact) IS NOT NULL
ORDER BY greatest(n_powerfact, p_powerfact) DESC
LIMIT 1000;
