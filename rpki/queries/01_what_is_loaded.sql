-- Coverage by trust anchor.
SELECT tal, count() AS months, sum(length(days)) AS days,
       formatReadableQuantity(sum(rows_loaded)) AS rows,
       min(month) AS first_month, max(month) AS last_month
FROM rpki_files FINAL GROUP BY tal ORDER BY sum(rows_loaded) DESC;
