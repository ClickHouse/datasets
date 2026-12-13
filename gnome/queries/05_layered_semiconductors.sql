-- Layered semiconductors that might exfoliate into 2D sheets. Stable GNoME materials that the Cheon
-- et al. algorithm classifies as 2D, with a band gap above 1 eV: candidates for the next MoS2.
SELECT
    material_id,
    formula,
    spacegroup_symbol,
    nsites,
    round(band_gap, 3) AS band_gap,
    round(formation_energy, 3) AS formation_energy,
    round(e_above_hull_mp, 3) AS below_mp_hull
FROM datasets.gnome
WHERE dimensionality = '2D' AND e_above_hull = 0 AND band_gap > 1
ORDER BY e_above_hull_mp
LIMIT 1000;
