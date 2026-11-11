-- The sixty-nine domains, and the row count FAO itself declares for each.
--
-- `rows_declared` comes from FAO's bulk catalogue and `rows_loaded` is what this copy holds.
-- Most sources do not tell you how many rows their file should have; this one does, so the two
-- columns are a reconciliation you can read.
SELECT
    code,
    name,
    topic,
    formatReadableQuantity(rows_loaded) AS rows,
    if(rows_loaded = rows_declared, 'ok', 'MISMATCH') AS against_the_catalogue,
    concat(toString(first_year), '-', toString(last_year)) AS span,
    updated
FROM faostat_datasets FINAL
ORDER BY rows_loaded DESC;
