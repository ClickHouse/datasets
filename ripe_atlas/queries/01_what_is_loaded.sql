-- Coverage by kind.
SELECT kind, count() AS days, min(stem) AS first, max(stem) AS last,
       formatReadableQuantity(sum(rows_loaded)) AS rows
FROM atlas_files FINAL GROUP BY kind ORDER BY kind;
