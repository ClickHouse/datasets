-- Coverage by source.
SELECT source, count() AS snapshots, min(stem) AS first, max(stem) AS last,
       formatReadableQuantity(sum(rows_loaded)) AS rows
FROM ip2asn_files FINAL GROUP BY source ORDER BY source;
