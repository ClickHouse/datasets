-- Why there is a fifth table: five percent of everything is missing.
--
-- The NA variant blanks five percent of the *distinct values* of each id column - so the rows
-- lost from id1 are whole groups, not a scattering - and five percent of the *rows* of each v
-- column. The group count drops from 100 to 95, a NULL group appears holding the rows of the
-- five that went, and every sum is short by about a twentieth.
--
-- The sum is not called `v1`: an output alias that repeats the name of the column it is
-- computed from shadows that column for the rest of the SELECT, and `countIf(v1 IS NULL)`
-- would then be asking whether a sum is null.
SELECT
    id1,
    count()             AS rows,
    countIf(v1 IS NULL) AS v1_missing,
    sum(v1)             AS v1_total
FROM h2o_g1_1e9_1e2_5_0
GROUP BY id1
ORDER BY id1 IS NOT NULL, id1
LIMIT 1000;
