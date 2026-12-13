-- Two-dimensional semiconductors close to stability. Single layers with a band gap in the range useful
-- for electronics (1-3 eV) and within 50 meV/atom of the 2D hull: the candidate pool beyond graphene
-- and MoS2.
SELECT
    material_id,
    formula,
    spacegroup,
    nsites,
    round(band_gap, 3) AS band_gap,
    round(band_gap_direct, 3) AS direct_gap,
    round(e_above_hull * 1000, 1) AS mev_above_hull
FROM datasets.alexandria
WHERE functional = 'PBE' AND dimensionality = 2
  AND band_gap BETWEEN 1 AND 3 AND e_above_hull < 0.05
ORDER BY e_above_hull, band_gap DESC
LIMIT 1000;
