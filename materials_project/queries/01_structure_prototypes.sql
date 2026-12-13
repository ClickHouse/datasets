-- The structure types nature reuses most: materials grouped by the mineral or prototype their
-- crystal structure matches, as robocrystallographer names it. Perovskites, Heuslers and spinels
-- are each a family of thousands of compounds sharing one arrangement of atoms.
SELECT
    mineral,
    count() AS materials,
    countIf(s.energy_above_hull = 0) AS stable,
    round(median(s.band_gap), 2) AS median_band_gap_ev,
    any(r.formula_pretty) AS example
FROM datasets.materials_project_robocrys AS r
INNER JOIN datasets.materials_project_summary AS s USING (material_id)
WHERE mineral != ''
GROUP BY mineral
ORDER BY materials DESC
LIMIT 1000;
