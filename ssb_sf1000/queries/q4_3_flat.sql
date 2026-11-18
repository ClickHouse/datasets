-- SSB Q4.3 over the denormalized table.
--
-- The same question as [q4_3](q4_3.sql), read from ssb_sf1000_lineorder_flat instead of joining
-- the star. Comparing the two is the point of the benchmark.
SELECT toYear(LO_ORDERDATE) AS year, S_CITY, P_BRAND, sum(LO_REVENUE - LO_SUPPLYCOST) AS profit
FROM ssb_sf1000_lineorder_flat
WHERE C_REGION = 'AMERICA' AND S_NATION = 'UNITED STATES' AND (year = 1997 OR year = 1998) AND P_CATEGORY = 'MFGR#14'
GROUP BY year, S_CITY, P_BRAND
ORDER BY year ASC, S_CITY ASC, P_BRAND ASC;
