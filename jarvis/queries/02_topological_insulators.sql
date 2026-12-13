-- Topological insulator candidates: materials whose spin-orbit spillage is at least 0.5 - a sign that
-- spin-orbit coupling inverts their bands - yet which keep a gap. Bi2Se3 and its family are the
-- famous ones; JARVIS screened the whole database for more.
SELECT
    jid,
    formula,
    spg_symbol,
    dimensionality,
    round(spillage, 2) AS spillage,
    round(optb88vdw_bandgap, 3) AS gap_ev,
    round(formation_energy_peratom, 3) AS formation_ev_per_atom
FROM datasets.jarvis_dft
WHERE spillage >= 0.5 AND optb88vdw_bandgap > 0.05 AND formation_energy_peratom < 0
ORDER BY spillage DESC
LIMIT 1000;
