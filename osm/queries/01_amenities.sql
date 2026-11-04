-- The most common amenities in the world.
SELECT amenity, count() AS c FROM osm_nodes WHERE amenity != '' GROUP BY amenity ORDER BY c DESC LIMIT 1000;
