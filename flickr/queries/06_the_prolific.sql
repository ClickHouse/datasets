-- The accounts with the most geotagged photos, and how far they range. A single owner covering
-- thousands of kilometres is usually an institution or a bot; a tight cluster is a person.
SELECT owner,
       count() AS photos,
       round(max(lat) - min(lat), 1) AS lat_span,
       round(max(lon) - min(lon), 1) AS lon_span,
       sum(count_views) AS total_views
FROM flickr_photos
GROUP BY owner
ORDER BY photos DESC
LIMIT 1000;
