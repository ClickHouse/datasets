-- Where the choice of functional decides stability: materials on the convex hull in GGA/GGA+U but
-- above it in r2SCAN, and the other way round, by number of elements. A computed "stable" is a
-- statement about a method as much as about a material.
SELECT
    g.nelements,
    count() AS in_both,
    countIf(g.is_stable AND NOT r.is_stable) AS stable_only_in_gga,
    countIf(r.is_stable AND NOT g.is_stable) AS stable_only_in_r2scan,
    countIf(g.is_stable AND r.is_stable) AS stable_in_both,
    round(median(r.formation_energy_per_atom - g.formation_energy_per_atom), 3) AS median_shift_ev_per_atom
FROM datasets.materials_project_thermo AS g
INNER JOIN datasets.materials_project_thermo AS r ON r.material_id = g.material_id
WHERE g.thermo_type = 'GGA_GGA+U' AND r.thermo_type = 'r2SCAN'
GROUP BY g.nelements
ORDER BY g.nelements;
