-- The densest employment in America: single census blocks with tens of thousands of jobs, and
-- what kind of work they are. These are individual skyscrapers, hospital campuses and airports.
SELECT leftPad(toString(w.w_geocode), 15, '0') AS block,
       x.ctyname AS county,
       w.C000 AS jobs,
       round(100 * w.CNS10 / w.C000) AS pct_finance,
       round(100 * w.CNS16 / w.C000) AS pct_health,
       round(100 * w.CNS20 / w.C000) AS pct_public,
       round(x.blklatdd, 4) AS lat, round(x.blklondd, 4) AS lon
FROM lodes_wac w
INNER JOIN lodes_xwalk x ON x.tabblk2020 = w.w_geocode
WHERE w.year = 2023
ORDER BY jobs DESC
LIMIT 1000;
