-- Rare-earth patterns of basalts by setting, normalised to chondrite
-- The ratio of light to heavy rare earths, (La/Yb)N, measures how enriched a magma's source was
-- and how little it melted. Mid-ocean ridge basalts are depleted (below 1); ocean islands and
-- continental rifts are strongly enriched. Chondrite values La 0.237 ppm and Yb 0.17 ppm
-- (McDonough and Sun 1995). Whole-rock basalts only.
WITH pairs AS
(
    SELECT file, row, any(tectonic_setting) AS setting,
           anyIf(value, item = 'LA(PPM)') AS la,
           anyIf(value, item = 'YB(PPM)') AS yb
    FROM georoc_values
    WHERE item IN ('LA(PPM)', 'YB(PPM)') AND material = 'WR' AND rock_name = 'BASALT'
    GROUP BY file, row
    HAVING la > 0 AND yb > 0
)
SELECT setting,
       count() AS basalts,
       round(median((la / 0.237) / (yb / 0.17)), 2) AS la_yb_n,
       round(quantile(0.1)((la / 0.237) / (yb / 0.17)), 2) AS p10,
       round(quantile(0.9)((la / 0.237) / (yb / 0.17)), 2) AS p90,
       bar(log10(median((la / 0.237) / (yb / 0.17))) + 1, 0, 3, 30) AS log_scale
FROM pairs
GROUP BY setting
HAVING basalts >= 200
ORDER BY la_yb_n;
