-- The densest minerals, by the density computed from the crystal structure, in g/cm3.
-- Native metals and alloys of the platinum group and gold lead the list.
SELECT
    mineral,
    round(max(density), 2) AS max_density,
    argMax(formula_sum, density) AS formula,
    argMax(space_group, density) AS space_group,
    count() AS structures
FROM datasets.amcsd_structures
WHERE kind = 'standard' AND mineral != '' AND density > 0
GROUP BY mineral
ORDER BY max_density DESC
LIMIT 1000;
