-- AFLOW's band-gap correction: insulators' PBE gaps beside the gaps fitted to experiment (Egap_fit,
-- a linear fit of measured against computed gaps), by crystal system. PBE underestimates gaps, and
-- the fitted gap is typically about twice the computed one.
SELECT
    crystal_system,
    count() AS insulators,
    round(avg(egap), 2) AS avg_pbe_gap_ev,
    round(avg(egap_fit), 2) AS avg_fitted_gap_ev,
    round(avg(egap_fit / egap), 2) AS avg_ratio,
    round(100 * countIf(egap_type = 'insulator-direct') / count(), 1) AS pct_direct
FROM datasets.aflow_entries FINAL
WHERE egap > 0.1 AND egap_fit IS NOT NULL AND crystal_system != ''
GROUP BY crystal_system
ORDER BY insulators DESC;
