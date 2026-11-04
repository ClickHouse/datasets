-- The tags people attach to geotagged photos.
SELECT tag, count() AS photos
FROM photos
ARRAY JOIN tags AS tag
WHERE tag != ''
GROUP BY tag
ORDER BY photos DESC
LIMIT 1000;
