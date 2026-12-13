-- The easiest 2D materials to peel off: monolayers ranked by exfoliation energy, the cost of lifting
-- one layer off its bulk crystal. Graphene's is about 70 meV/atom; under 200 counts as easily
-- exfoliable. With each monolayer's band gap, because a 2D semiconductor is what a device wants.
SELECT
    jid,
    formula,
    spg_symbol,
    round(exfoliation_energy) AS exfoliation_mev_per_atom,
    round(optb88vdw_bandgap, 2) AS gap_optb88vdw,
    round(mbj_bandgap, 2) AS gap_mbj,
    round(magmom_outcar, 1) AS magnetic_moment
FROM datasets.jarvis_dft
WHERE dataset = 'dft_2d' AND exfoliation_energy > 0
  AND optb88vdw_bandgap > 0.5
ORDER BY exfoliation_energy
LIMIT 1000;
