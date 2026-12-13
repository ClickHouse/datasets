-- The tallest buildings with a name.
SELECT name, height, num_floors, lat, lon FROM overture_buildings WHERE name != '' AND height > 0 ORDER BY height DESC LIMIT 1000;
