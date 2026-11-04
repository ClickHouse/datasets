-- What the archive gave us, month by month: file size, rows, and the implied spots per day.
SELECT month, file, formatReadableSize(bytes) AS compressed, rows_loaded,
       round(rows_loaded / toDayOfMonth(month + INTERVAL 1 MONTH - INTERVAL 1 DAY)) AS per_day
FROM wspr_files FINAL
ORDER BY month DESC
LIMIT 1000;
