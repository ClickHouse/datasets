-- Coverage by registry.
SELECT registry, count() AS months, sum(length(days)) AS days,
       min(month) AS first_month, max(month) AS last_month,
       formatReadableQuantity(sum(rows_loaded)) AS rows,
       round(100 * sum(extended) / sum(length(days)), 1) AS pct_extended_format
FROM rir_delegation_files FINAL GROUP BY registry ORDER BY registry;
