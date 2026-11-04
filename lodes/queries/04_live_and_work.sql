-- How self-contained is a county? The share of the jobs in it that are held by people who also
-- live in it - the measure that separates a city from a dormitory suburb.
SELECT x.ctyname AS county,
       sum(o.S000) AS jobs,
       round(100 * sumIf(o.S000, intDiv(o.w_geocode, 10000000000) = intDiv(o.h_geocode, 10000000000))
             / sum(o.S000), 1) AS pct_live_and_work_here
FROM lodes_od o
INNER JOIN lodes_xwalk x ON x.tabblk2020 = o.w_geocode
WHERE o.year = 2023
GROUP BY county
HAVING jobs > 100000
ORDER BY pct_live_and_work_here
LIMIT 1000;
