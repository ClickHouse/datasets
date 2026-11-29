-- The band gap problem, measured: for the 21,000 materials JARVIS computed with both functionals,
-- how much smaller the ordinary OptB88vdW gap is than the TBmBJ gap, which tracks experiment. The
-- wider the gap, the more GGA misses in absolute terms, and 761 materials it calls metals have a
-- TBmBJ gap.
SELECT
    multiIf(mbj_bandgap < 0.1, '0 (metal)', mbj_bandgap < 1, '0.1-1', mbj_bandgap < 2, '1-2',
            mbj_bandgap < 3, '2-3', mbj_bandgap < 5, '3-5', '5+') AS mbj_gap_ev,
    count() AS materials,
    round(avg(optb88vdw_bandgap), 2) AS avg_optb88vdw_gap,
    round(avg(mbj_bandgap), 2) AS avg_mbj_gap,
    round(avgIf(optb88vdw_bandgap / mbj_bandgap, mbj_bandgap >= 0.1), 2) AS ratio,
    countIf(optb88vdw_bandgap < 0.01 AND mbj_bandgap >= 0.1) AS gga_says_metal
FROM datasets.jarvis_dft
WHERE mbj_bandgap IS NOT NULL
GROUP BY mbj_gap_ev
ORDER BY min(mbj_bandgap);
