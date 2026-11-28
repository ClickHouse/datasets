-- What is loaded: days, programmes, files and rows per year, against the daily inventories
SELECT toYear(day) AS year, count() AS days, sum(shows) AS programmes, sum(files_loaded) AS files,
    sum(files_listed) - sum(files_loaded) AS files_missing, sum(rows_loaded) AS rows,
    formatReadableSize(sum(compressed_bytes)) AS gzipped
FROM datasets.gdelt_tv_days FINAL
GROUP BY year ORDER BY year;
