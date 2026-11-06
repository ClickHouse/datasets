-- What is in here: every file the loader took, and what came out of it.
SELECT dataset, part, count() AS files, min(year) AS first_year, max(year) AS last_year,
       formatReadableQuantity(sum(rows)) AS total_rows,
       formatReadableSize(sum(bytes)) AS downloaded,
       max(createdate) AS newest_vintage
FROM lodes_files FINAL
GROUP BY dataset, part
ORDER BY dataset, part;
