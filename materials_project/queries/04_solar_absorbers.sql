-- Candidate solar absorbers: stable, experimentally known, non-magnetic semiconductors with a direct
-- band gap in the range that suits a single-junction solar cell (1.1-1.7 eV in GGA). GGA band gaps
-- are systematically too small - silicon comes out at 0.6 eV - so these are leads, not answers.
SELECT
    legacy_material_id AS mpid,
    formula_pretty,
    spacegroup_symbol,
    round(band_gap, 2) AS gap_ev,
    round(density, 2) AS density,
    length(database_ids['icsd']) AS icsd_entries
FROM datasets.materials_project_summary
WHERE is_stable AND NOT deprecated AND NOT theoretical
  AND is_gap_direct AND band_gap BETWEEN 1.1 AND 1.7
  AND NOT ifNull(is_magnetic, false)
  AND NOT hasAny(elements, ['Tc', 'Pm', 'Po', 'At', 'Rn', 'Fr', 'Ra', 'Ac', 'Pa', 'U', 'Np', 'Pu'])
ORDER BY nelements, icsd_entries DESC
LIMIT 1000;
