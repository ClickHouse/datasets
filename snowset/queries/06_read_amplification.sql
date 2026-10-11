-- Pruning, measured. scan_original_files is how many files the table had, scan_files how many
-- survived partition pruning. The ratio is what the metadata layer saved, and the queries at the
-- bottom of this list are the ones whose predicates pruned nothing.
SELECT
    multiIf(scan_original_files < 100, '   <100 files',
            scan_original_files < 10000, ' <10k files',
            scan_original_files < 1000000, '  <1M files', '>=1M files') AS table_size,
    count() AS queries,
    round(100 * avg(scan_files / scan_original_files), 2) AS pct_files_scanned,
    formatReadableSize(sum(scan_bytes)) AS bytes_scanned
FROM snowset_queries
WHERE scan_original_files > 0
GROUP BY table_size ORDER BY min(scan_original_files);
