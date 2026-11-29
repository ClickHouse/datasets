-- How good are classical potentials? The bulk modulus each potential in JARVIS-FF predicts for a
-- crystal, against the DFT value for the same Materials Project structure in JARVIS-DFT, by LAMMPS
-- pair style. The median error is the number to know before running a million-atom simulation.
SELECT
    multiIf(potential LIKE '%.eam.alloy', 'eam/alloy', potential LIKE '%.eam.fs', 'eam/fs',
            potential LIKE '%.set', 'eam (setfl)', potential LIKE '%comb3%', 'comb3',
            potential LIKE '%comb%', 'comb', potential LIKE '%tersoff%', 'tersoff',
            potential LIKE '%reax%', 'reaxff', potential LIKE '%snap%', 'snap',
            potential LIKE '%airebo%', 'airebo', potential LIKE '%.sw', 'stillinger-weber',
            splitByChar('.', potential)[-1]) AS pair_style,
    uniqExact(potential) AS potentials,
    count() AS comparisons,
    round(median(abs(f.bulk_modulus_kv - d.bulk_modulus_kv) / d.bulk_modulus_kv) * 100, 1) AS median_error_pct,
    round(quantile(0.9)(abs(f.bulk_modulus_kv - d.bulk_modulus_kv) / d.bulk_modulus_kv) * 100, 1) AS p90_error_pct
FROM datasets.jarvis_ff AS f
INNER JOIN datasets.jarvis_dft AS d ON d.reference = f.reference AND d.dataset = 'dft_3d'
WHERE f.bulk_modulus_kv > 0 AND d.bulk_modulus_kv > 10
GROUP BY pair_style
HAVING comparisons >= 20
ORDER BY median_error_pct;
