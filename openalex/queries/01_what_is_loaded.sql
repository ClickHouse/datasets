-- The release, and what came out of it: the manifest's record count beside ours, per table.
SELECT target, max(snapshot_date) AS release, count() AS files,
       sum(source_rows) AS manifest_records, sum(rows_loaded) AS rows_loaded,
       formatReadableSize(sum(bytes)) AS parquet
FROM openalex_files FINAL
GROUP BY target
ORDER BY rows_loaded DESC;
