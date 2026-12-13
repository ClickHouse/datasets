-- The most magnetic stable crystals: total magnetisation per atom, among compounds on the PBE hull.
-- Expect Fe, Co, Mn and the heavy rare earths, in the order of their moments.
SELECT
    material_id,
    formula,
    spacegroup,
    nsites,
    round(abs(total_magnetization) / nsites, 3) AS bohr_magnetons_per_atom,
    round(formation_energy, 3) AS formation_energy
FROM datasets.alexandria
WHERE functional = 'PBE' AND dimensionality = 3 AND e_above_hull = 0 AND nelements >= 2
ORDER BY bohr_magnetons_per_atom DESC
LIMIT 1000;
