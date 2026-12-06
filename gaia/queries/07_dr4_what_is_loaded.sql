-- How much of Gaia DR4 is here, table by table. DR4 is 142 tables and 395 billion rows, loaded over
-- days from the smallest table up; dr4_files records every file only once its rows are checked in.
SELECT
    table,
    count() AS files,
    sum(rows) AS rows,
    formatReadableSize(sum(bytes)) AS parquet_size,
    max(loaded_at) AS last_loaded
FROM dr4_files FINAL
GROUP BY table
ORDER BY rows DESC;
