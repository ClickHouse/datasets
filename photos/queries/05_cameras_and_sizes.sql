-- What people upload: original formats, media types and the largest size available.
SELECT originalformat, media, arrayLast(x -> true, sizes) AS largest_size, count() AS photos
FROM photos
GROUP BY originalformat, media, largest_size
ORDER BY photos DESC
LIMIT 25;
