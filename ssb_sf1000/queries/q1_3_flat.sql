-- SSB Q1.3 over the denormalized table.
--
-- The same question as [q1_3](q1_3.sql), read from ssb_sf1000_lineorder_flat instead of joining
-- the star. Comparing the two is the point of the benchmark.
SELECT sum(LO_EXTENDEDPRICE * LO_DISCOUNT) AS revenue
FROM ssb_sf1000_lineorder_flat
WHERE D_WEEKNUMINYEAR = 6 AND D_YEAR = 1994 AND LO_DISCOUNT BETWEEN 5 AND 7 AND LO_QUANTITY BETWEEN 26 AND 35;
