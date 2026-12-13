-- What people shoot with. Machine tags are structured tags Flickr derives or clients attach, and
-- the EXIF-derived camera ones live under the `camera` namespace.
SELECT machine_tags['camera'] AS camera, count() AS photos
FROM flickr_photos
WHERE camera != ''
GROUP BY camera
ORDER BY photos DESC
LIMIT 1000;
