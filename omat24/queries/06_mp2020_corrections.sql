-- Which chemistry the Materials Project 2020 corrections touch, and by how much.
--
-- Raw DFT energies of oxides, fluorides and transition metals computed with a Hubbard U are not
-- comparable with each other without empirical corrections, which the source computed for every
-- structure. Per anion or U element: the share corrected and the mean correction per atom.
SELECT
    element,
    count() AS calculations,
    round(100 * countIf(length(energy_adjustments_mp2020) > 0) / count(), 1) AS pct_corrected,
    round(avg((energy_corrected_mp2020 - energy) / natoms), 3) AS mean_correction_ev_per_atom,
    countIf(energy_corrected_mp2020 IS NULL) AS no_correction_possible
FROM omat24
ARRAY JOIN elements AS element
WHERE subset != 'sAlex'
  AND element IN ('O', 'F', 'S', 'Se', 'Te', 'N', 'Cl', 'H', 'Co', 'Cr', 'Fe', 'Mn', 'Mo', 'Ni', 'V', 'W')
GROUP BY element
ORDER BY mean_correction_ev_per_atom;
