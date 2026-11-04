-- Coverage by kind and collector.
SELECT kind, collector, count() AS days, sum(files) AS files,
       formatReadableSize(sum(compressed_bytes)) AS mrt_bytes,
       formatReadableQuantity(sum(rows_loaded)) AS rows,
       min(day) AS first_day, max(day) AS last_day
FROM bgp_files FINAL GROUP BY kind, collector ORDER BY kind, sum(rows_loaded) DESC LIMIT 1000;
