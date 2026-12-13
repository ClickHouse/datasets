-- Checking your own graph algorithm against the benchmark's answer.
--
-- The example is weakly connected components, the cheapest of the five to recompute. Rather than
-- implement it, this takes the shape of the comparison: join your result to the reference on
-- vertex and count the disagreements. For PageRank, compare with a tolerance instead of equality
-- - floating point summation order differs between implementations.
--
-- Note that component labels are arbitrary: two correct WCC results can disagree on every label
-- while partitioning the graph identically. Compare the partition, not the numbers - group both
-- sides by label and compare the multiset of component sizes, which is what this does.
WITH reference AS (
    SELECT value AS label, count() AS size
    FROM twitter_mpi_reference
    WHERE algorithm = 'wcc'
    GROUP BY label
)
SELECT size AS component_size, count() AS components
FROM reference
GROUP BY size
ORDER BY size DESC
LIMIT 1000;
