-- Pressure in the molecular dynamics runs, at 1000 K and at 3000 K.
--
-- Pressure is minus the mean of the three normal stress components; the stress is in eV per cubic
-- angstrom, and 1 eV/A^3 is 160.2 GPa. Heating to 3000 K roughly triples it. The cell volume
-- column is the surprise: within one run it does not change, in the npt subsets as much as in the
-- nvt ones (measured on the validation files, 2026-11-29), so the ensemble in the name describes
-- how the runs were generated rather than anything that varies between these frames.
SELECT
    subset,
    count() AS runs,
    round(avg(p), 2) AS mean_pressure_gpa,
    round(quantile(0.05)(p), 2) AS p05_gpa,
    round(quantile(0.95)(p), 2) AS p95_gpa,
    round(avg(volume_spread), 4) AS mean_volume_stddev_within_a_run
FROM
(
    SELECT
        subset,
        replaceRegexpOne(sid, '_\\d+$', '') AS run,
        avg(-(stress[1] + stress[2] + stress[3]) / 3 * 160.21766) AS p,
        stddevPop(abs(
            cell[1][1] * (cell[2][2] * cell[3][3] - cell[2][3] * cell[3][2])
          - cell[1][2] * (cell[2][1] * cell[3][3] - cell[2][3] * cell[3][1])
          + cell[1][3] * (cell[2][1] * cell[3][2] - cell[2][2] * cell[3][1]))) AS volume_spread
    FROM omat24
    WHERE subset LIKE 'aimd-%'
    GROUP BY subset, run
)
GROUP BY subset
ORDER BY subset;
