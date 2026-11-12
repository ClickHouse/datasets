-- Why there is a fifth table: five percent of everything is missing.
--
-- The NA variant blanks five percent of the *distinct values* of each id column - so the rows
-- lost from id1 are whole groups, not a scattering - and five percent of the *rows* of each v
-- column. The group count drops from 100 to 95, a NULL group appears holding the rows of the
-- five that went, and every sum is short by about a twentieth.
SELECT
    id1,
    count()            AS rows,
    countIf(v1 IS NULL) AS v1_missing,
    sum(v1)            AS v1
FROM h2o_g1_1e9_1e2_5_0
GROUP BY id1
ORDER BY id1 IS NOT NULL, id1
LIMIT 10;
