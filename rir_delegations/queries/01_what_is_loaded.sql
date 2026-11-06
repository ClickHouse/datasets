-- Coverage by registry.
-- `days` is an array column and `total_days` is the count of its elements. They are named
-- differently on purpose: aliasing the sum back to `days` would redefine it for the whole
-- SELECT, and the second `length(days)` would be asked for the length of a number.
SELECT registry, count() AS months, sum(length(days)) AS total_days,
       min(month) AS first_month, max(month) AS last_month,
       formatReadableQuantity(sum(rows_loaded)) AS total_rows,
       round(100 * sum(extended) / sum(length(days)), 1) AS pct_extended_format
FROM rir_delegation_files FINAL GROUP BY registry ORDER BY registry;
