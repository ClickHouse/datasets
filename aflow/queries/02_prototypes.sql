-- The structure prototypes of real crystals: AFLOW labels every relaxed structure with its prototype
-- (A_cF4_225_a is the copper/fcc structure, AB_cF8_225_a_b rock salt, AB_cF8_216_a_c zincblende).
-- Counted over the experimentally reported structures of the ICSD catalog.
SELECT
    prototype_label_relax,
    count() AS structures,
    uniqExact(arrayStringConcat(arraySort(species), '-')) AS chemical_systems,
    any(compound) AS example,
    round(avg(nspecies), 1) AS avg_species
FROM datasets.aflow_entries FINAL
WHERE catalog = 'ICSD' AND prototype_label_relax != ''
GROUP BY prototype_label_relax
ORDER BY structures DESC
LIMIT 1000;
