-- Question 8: the largest two v3 in each id6 group. A top-N-per-group over ten million groups.
--
-- `LIMIT 2 BY id6` says exactly that. It replaces an array construction -
-- `arraySlice(arrayReverseSort(groupArray(v3)), 1, 2)` - which is what the benchmark's own
-- ClickHouse script writes, and which collects all hundred values of every group in order to
-- throw ninety-eight of them away. Measured on the billion-row table, warm cache:
--
--     LIMIT 2 BY id6                        200 s   11.2 GiB peak
--     groupArray + arraySlice (was here)    228 s   24.2 GiB
--     groupArraySorted(2)                   289 s    2.6 GiB
--
-- All three read the same 11.18 GiB and answer the same question; what differs is what each
-- builds on top of the scan. `groupArraySorted(2)(-v3)` keeps two values per group in the
-- aggregate state rather than a hundred, and is the one to reach for when memory is the
-- constraint rather than time.
--
-- The tie-break is written out rather than left to chance: v3 carries six decimals over 0..100
-- across a billion rows, so thousands of rows share the highest values and `ORDER BY v3 DESC`
-- on its own returns a different twenty every run.
SELECT id6, v3
FROM h2o_g1_1e9_1e2_0_0
ORDER BY v3 DESC, id6
LIMIT 2 BY id6
LIMIT 20;
