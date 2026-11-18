-- SSB Q2.1 over the denormalized table.
--
-- The same question as [q2_1](q2_1.sql), read from ssb_sf1000_lineorder_flat instead of joining
-- the star. Comparing the two is the point of the benchmark.
SELECT sum(LO_REVENUE), toYear(LO_ORDERDATE) AS year, P_BRAND
FROM ssb_sf1000_lineorder_flat
WHERE P_CATEGORY = 'MFGR#12' AND S_REGION = 'AMERICA'
GROUP BY year, P_BRAND
ORDER BY year, P_BRAND;
