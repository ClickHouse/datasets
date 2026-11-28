-- What the newest build was made from: one line per table, with its UCDP version, how many files
-- it came from and how many rows they held. Every table is rebuilt whenever the list of files on
-- ucdp.uu.se/downloads/ changes, and the load refuses to swap a table whose row count differs
-- from the count taken from its files.
SELECT
    table_name,
    if(table_name = 'ucdp_ged_candidate', concat(min(release), ' .. ', max(release)), any(release)) AS version,
    count() AS files,
    sum(source_rows) AS rows,
    formatReadableSize(sum(bytes)) AS downloaded,
    any(build) AS built
FROM ucdp_files
WHERE build = (SELECT max(build) FROM ucdp_files)
GROUP BY table_name
ORDER BY table_name;
