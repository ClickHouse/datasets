-- The cameras behind the photos, from the EXIF tags of the images LAION downloaded.
SELECT JSONExtractString(exif, 'Image Make') AS make, JSONExtractString(exif, 'Image Model') AS model, count() AS photos
FROM relaion_5b
WHERE exif LIKE '%Image Model%'
GROUP BY make, model
ORDER BY photos DESC
LIMIT 1000;
