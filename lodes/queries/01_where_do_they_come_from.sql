-- Where do the people who work in Manhattan live? Half a million commutes, by home county.
--
-- The first ten digits of a block code are its county FIPS, so this needs no join to find the
-- workplace - only to name the home counties.
SELECT x.ctyname AS home_county,
       sum(o.S000) AS jobs,
       round(100 * sum(o.SE03) / sum(o.S000), 1) AS pct_earning_over_40k
FROM lodes_od o
INNER JOIN lodes_xwalk x ON x.tabblk2020 = o.h_geocode
WHERE o.year = 2023 AND intDiv(o.w_geocode, 10000000000) = 36061     -- New York County, NY
GROUP BY home_county
ORDER BY jobs DESC
LIMIT 25;
