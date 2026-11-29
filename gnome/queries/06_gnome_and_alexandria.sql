-- GNoME and Alexandria on the same compositions. Of the compositions GNoME found on its hull, how many
-- Alexandria also placed on its own PBE hull, and whether the two agree on the formation energy. Both
-- are PBE with the same pseudopotentials and both write formulas the pymatgen way, so they join on formula.
SELECT
    g.nelements AS nelements,
    count() AS shared_compositions,
    round(median(abs(g.formation_energy - a.formation_energy)) * 1000, 1) AS median_difference_mev,
    round(corr(g.formation_energy, a.formation_energy), 4) AS correlation
FROM
(
    SELECT formula, any(nelements) AS nelements, min(formation_energy) AS formation_energy
    FROM datasets.gnome WHERE e_above_hull = 0 GROUP BY formula
) AS g
INNER JOIN
(
    SELECT formula, min(formation_energy) AS formation_energy
    FROM datasets.alexandria
    WHERE functional = 'PBE' AND dimensionality = 3 AND e_above_hull = 0
    GROUP BY formula
) AS a USING (formula)
GROUP BY nelements
ORDER BY nelements;
