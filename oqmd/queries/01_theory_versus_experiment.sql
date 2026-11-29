-- How good is DFT at formation energies? OQMD's lowest-energy structure for each composition against
-- the experimental formation energies OQMD itself collected. The famous answer is about 0.1 eV/atom
-- mean absolute error; this shows where it is better and worse, by number of elements and by sign.
SELECT
    nelements,
    count() AS compositions,
    round(avg(abs(o.formation_energy - x.experiment)), 3) AS mean_abs_error,
    round(median(o.formation_energy - x.experiment), 3) AS median_error,
    round(corr(o.formation_energy, x.experiment), 4) AS correlation
FROM
(
    SELECT composition, any(nelements) AS nelements, min(formation_energy) AS formation_energy
    FROM datasets.oqmd
    WHERE NOT is_duplicate
    GROUP BY composition
) AS o
INNER JOIN
(
    SELECT composition_id AS composition, avg(delta_e) AS experiment
    FROM datasets.oqmd_expt_formation_energies
    WHERE dft = 0 AND delta_e IS NOT NULL
    GROUP BY composition
) AS x USING (composition)
GROUP BY nelements
ORDER BY nelements;
