-- The most common space groups among mineral species, out of the 230 possible.
-- A handful of groups - P 21/c in its settings, C 2/m, P -1, P n m a - hold a large share of minerals.
SELECT
    space_group,
    any(crystal_system) AS crystal_system,
    uniqExact(mineral) AS mineral_species,
    count() AS structures,
    arraySort(groupUniqArray(5)(mineral)) AS examples
FROM datasets.amcsd_structures
WHERE kind = 'standard' AND mineral != '' AND space_group != ''
GROUP BY space_group
ORDER BY mineral_species DESC
LIMIT 1000;
