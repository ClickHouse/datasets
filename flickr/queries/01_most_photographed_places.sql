-- The most photographed spots on Earth, at about 100 m resolution. Rounding to three decimal
-- places is roughly a 110 m cell at the equator and less as you go poleward.
SELECT round(lat, 3) AS lat_cell, round(lon, 3) AS lon_cell,
       count() AS photos, uniq(owner) AS photographers,
       topK(3)(arrayJoin(tags)) AS common_tags
FROM flickr_photos
GROUP BY lat_cell, lon_cell
ORDER BY photos DESC
LIMIT 1000;
