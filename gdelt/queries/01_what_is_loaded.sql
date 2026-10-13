-- Coverage by generation and kind.
SELECT kind, version, count() AS units, sum(files) AS files,
       formatReadableSize(sum(compressed_bytes)) AS compressed,
       formatReadableQuantity(sum(rows_loaded)) AS rows,
       min(stem) AS first, max(stem) AS last
FROM gdelt_files FINAL GROUP BY kind, version ORDER BY kind, version;
