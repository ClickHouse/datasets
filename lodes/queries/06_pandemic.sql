-- What the pandemic did to where work happens. LODES counts a job at the employer's reported
-- worksite, so a workforce that went home does not move - but hiring, closures and relocations
-- do show, and the downtown blocks that lost the most are not the ones that lost the most people.
SELECT x.cbsaname AS metro,
       round(sum(if(w.year = 2019, w.C000, 0)) / 1e3) AS jobs_2019_k,
       round(sum(if(w.year = 2023, w.C000, 0)) / 1e3) AS jobs_2023_k,
       round(100.0 * (sum(if(w.year = 2023, w.C000, 0)) - sum(if(w.year = 2019, w.C000, 0)))
             / sum(if(w.year = 2019, w.C000, 0)), 1) AS pct_change
FROM lodes_wac w
INNER JOIN lodes_xwalk x ON x.tabblk2020 = w.w_geocode
WHERE w.year IN (2019, 2023) AND x.cbsa != '99999'
GROUP BY metro
HAVING jobs_2019_k > 200
ORDER BY pct_change
LIMIT 1000;
