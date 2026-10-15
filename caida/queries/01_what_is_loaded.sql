-- Coverage by kind.
SELECT kind, count() AS units, sum(length(days)) AS snapshot_days,
       formatReadableQuantity(sum(rows_loaded)) AS rows,
       min(stem) AS first, max(stem) AS last
FROM caida_files FINAL GROUP BY kind ORDER BY kind;
