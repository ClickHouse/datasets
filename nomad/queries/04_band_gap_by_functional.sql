-- The band-gap problem of DFT, measured: the same materials' gaps from GGA against hybrid functionals.
-- GGA famously underestimates gaps; hybrids (HSE, PBE0) open them up. One row per material that has
-- both, ordered by how many entries back the comparison.
SELECT
    material_id,
    any(formula_reduced) AS formula,
    round(medianIf(arrayMax(band_gaps), xc_functional_type = 'GGA'), 2) AS gga_gap_ev,
    round(medianIf(arrayMax(band_gaps), xc_functional_type = 'hybrid'), 2) AS hybrid_gap_ev,
    round(hybrid_gap_ev / nullIf(gga_gap_ev, 0), 2) AS ratio,
    countIf(xc_functional_type = 'GGA') AS gga_entries,
    countIf(xc_functional_type = 'hybrid') AS hybrid_entries
FROM datasets.nomad_entries
WHERE material_id != '' AND notEmpty(band_gaps) AND xc_functional_type IN ('GGA', 'hybrid')
GROUP BY material_id
HAVING gga_entries > 0 AND hybrid_entries > 0 AND gga_gap_ev > 0.1
ORDER BY gga_entries + hybrid_entries DESC
LIMIT 1000;
