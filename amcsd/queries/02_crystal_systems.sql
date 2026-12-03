-- How symmetric are minerals? Distinct mineral species by crystal system, against synthetic phases.
-- Monoclinic leads among natural minerals; the synthetic compounds mineralogists study lean cubic.
SELECT
    crystal_system,
    uniqExactIf(mineral, mineral != '') AS mineral_species,
    countIf(mineral = '') AS synthetic_structures,
    round(100 * mineral_species / sum(mineral_species) OVER (), 1) AS pct_of_species
FROM datasets.amcsd_structures
WHERE kind = 'standard' AND crystal_system != ''
GROUP BY crystal_system
ORDER BY mineral_species DESC;
