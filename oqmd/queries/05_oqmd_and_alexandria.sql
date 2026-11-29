-- OQMD against Alexandria: the same compositions on both convex hulls. Formulas are written
-- differently in the two (qmpy sorts elements alphabetically, pymatgen by electronegativity), so the
-- join key is rebuilt from each structure's own atoms: the reduced composition, elements sorted.
-- Formation energies differ systematically because each database fits its own elemental references.
SELECT
    o.nelements AS nelements,
    count() AS shared_hull_compositions,
    round(median(o.formation_energy - a.formation_energy) * 1000, 1) AS median_difference_mev,
    round(corr(o.formation_energy, a.formation_energy), 4) AS correlation
FROM
(
    WITH
        arraySort(arrayDistinct(species)) AS els,
        arrayMap(e -> toUInt64(countEqual(species, e)), els) AS counts,
        arrayFold((acc, x) -> gcd(acc, x), arrayPopFront(counts), counts[1]) AS g
    SELECT
        arrayStringConcat(arrayMap((e, n) -> concat(e, toString(intDiv(n, greatest(g, 1)))), els, counts)) AS reduced,
        any(nelements) AS nelements,
        min(formation_energy) AS formation_energy
    FROM datasets.oqmd
    WHERE stability <= 0 AND NOT is_duplicate AND length(species) > 0
    GROUP BY reduced
) AS o
INNER JOIN
(
    WITH
        arraySort(arrayDistinct(species)) AS els,
        arrayMap(e -> toUInt64(countEqual(species, e)), els) AS counts,
        arrayFold((acc, x) -> gcd(acc, x), arrayPopFront(counts), counts[1]) AS g
    SELECT
        arrayStringConcat(arrayMap((e, n) -> concat(e, toString(intDiv(n, greatest(g, 1)))), els, counts)) AS reduced,
        min(formation_energy) AS formation_energy
    FROM datasets.alexandria
    WHERE functional = 'PBE' AND dimensionality = 3 AND e_above_hull = 0
    GROUP BY reduced
) AS a USING (reduced)
GROUP BY nelements
ORDER BY nelements;
