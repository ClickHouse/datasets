-- The space groups nature prefers. The symmetry of every stable PBE crystal, with the most common
-- structural prototypes in each.
SELECT
    spacegroup,
    count() AS stable_crystals,
    topK(3)(prototype_id) AS common_prototypes,
    any(formula) AS example
FROM datasets.alexandria
WHERE functional = 'PBE' AND dimensionality = 3 AND e_above_hull = 0
GROUP BY spacegroup
ORDER BY stable_crystals DESC
LIMIT 1000;
