-- The highest-Tc conventional superconductors predicted from first principles: electron-phonon
-- coupling computed with DFPT and Tc from the McMillan-Allen-Dynes formula, for dynamically stable
-- bulk materials. MgB2, the conventional record holder at ambient pressure (39 K measured, 33 K here),
-- is the yardstick. Some materials appear under two JARVIS ids, one per duplicate calculation.
SELECT
    s.jid,
    d.formula,
    d.spg_symbol,
    round(s.tc, 1) AS tc_k,
    round(s.lambda, 2) AS lambda,
    round(s.wlog) AS wlog_k
FROM datasets.jarvis_supercon AS s
INNER JOIN datasets.jarvis_dft AS d ON d.jid = s.jid AND d.dataset = 'dft_3d'
WHERE s.dataset = 'supercon_3d' AND s.stability = 'stable'
ORDER BY s.tc DESC
LIMIT 1000;
