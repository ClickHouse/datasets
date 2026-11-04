-- The most common file extensions across popular repositories, by total size.
SELECT extension, count() AS files, formatReadableSize(sum(size)) AS total FROM github_repository_files GROUP BY extension ORDER BY sum(size) DESC LIMIT 1000;
