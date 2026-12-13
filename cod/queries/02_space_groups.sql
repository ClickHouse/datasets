-- The most common space groups among measured crystals: P2₁/c and P-1 hold over half of all structures.
-- Molecules pack most efficiently with inversion centres and screw axes; minerals favour high symmetry.
SELECT
    space_group_number,
    any(space_group_hm) AS symbol,
    anyIf(crystal_system, crystal_system != '') AS crystal_system,
    count() AS structures,
    round(100 * count() / sum(count()) OVER (), 2) AS pct,
    countIf(mineral != '') AS minerals
FROM datasets.cod_structures
WHERE space_group_number IS NOT NULL
GROUP BY space_group_number
ORDER BY structures DESC
LIMIT 1000;
