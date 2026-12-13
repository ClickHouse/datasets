-- The versions of stb_image.h vendored into the most repositories. The same content has the same sha1 wherever it was copied, so each row is one version.
SELECT hex(sha1) AS sha1, any(size) AS bytes, uniqExact(org, repo) AS repositories
FROM cpp
WHERE file_name = 'stb_image.h'
GROUP BY sha1
ORDER BY repositories DESC
LIMIT 1000;
