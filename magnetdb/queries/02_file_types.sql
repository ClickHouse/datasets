-- What people share: files by extension, counted and weighed.
SELECT
    lowerUTF8(extract(path, '\\.([A-Za-z0-9]{1,8})$')) AS extension,
    count() AS files,
    formatReadableSize(sum(size)) AS total_size,
    formatReadableSize(avg(size)) AS avg_size
FROM magnetdb_files
GROUP BY extension
ORDER BY files DESC
LIMIT 1000;
