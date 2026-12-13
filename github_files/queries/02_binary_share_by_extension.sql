-- How much of each file type is binary. Reads the path and size columns of the whole table, never the content.
SELECT lower(extract(path, '\\.([A-Za-z0-9]{1,8})$')) AS ext,
       count() AS files,
       formatReadableSize(sum(size)) AS bytes,
       round(avg(is_valid_utf8 = 0), 3) AS binary_share
FROM github_files
GROUP BY ext
ORDER BY sum(size) DESC
LIMIT 1000;
