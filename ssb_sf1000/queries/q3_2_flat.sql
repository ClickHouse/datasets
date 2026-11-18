-- SSB Q3.2 over the denormalized table.
--
-- The same question as [q3_2](q3_2.sql), read from ssb_sf1000_lineorder_flat instead of joining
-- the star. Comparing the two is the point of the benchmark.
SELECT C_CITY, S_CITY, toYear(LO_ORDERDATE) AS year, sum(LO_REVENUE) AS revenue
FROM ssb_sf1000_lineorder_flat
WHERE C_NATION = 'UNITED STATES' AND S_NATION = 'UNITED STATES' AND year >= 1992 AND year <= 1997
GROUP BY C_CITY, S_CITY, year
ORDER BY year ASC, revenue DESC;
