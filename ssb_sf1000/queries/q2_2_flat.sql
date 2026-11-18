-- SSB Q2.2 over the denormalized table.
--
-- The same question as [q2_2](q2_2.sql), read from ssb_sf1000_lineorder_flat instead of joining
-- the star. Comparing the two is the point of the benchmark.
SELECT sum(LO_REVENUE), toYear(LO_ORDERDATE) AS year, P_BRAND
FROM ssb_sf1000_lineorder_flat
WHERE P_BRAND >= 'MFGR#2221' AND P_BRAND <= 'MFGR#2228' AND S_REGION = 'ASIA'
GROUP BY year, P_BRAND
ORDER BY year, P_BRAND;
