-- What the archive gave us, month by month, with RBN's own row count beside ours.
-- source_rows is 0 before the files started carrying a footer line.
SELECT month, length(days) AS days, formatReadableSize(bytes) AS compressed,
       source_rows, rows_loaded, source_rows = rows_loaded AS agree
FROM rbn_files FINAL
ORDER BY month DESC
LIMIT 1000;
