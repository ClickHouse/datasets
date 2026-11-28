-- The files each table was built from in its newest build: how many, which Dataverse version,
-- how many rows they held and how many of those were exact repeats (loaded once).
SELECT
    table_name,
    version,
    count() AS files,
    sum(source_rows) AS rows_in_files,
    sum(duplicate_rows) AS exact_repeats,
    rows_in_files - exact_repeats AS rows_loaded,
    formatReadableSize(sum(bytes)) AS downloaded,
    max(loaded_at) AS built
FROM icews_files
WHERE (table_name, loaded_at) IN (SELECT table_name, max(loaded_at) FROM icews_files GROUP BY table_name)
GROUP BY table_name, version
ORDER BY table_name;
