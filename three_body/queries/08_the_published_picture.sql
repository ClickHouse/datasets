-- The plot the authors published, as they published it.
--
--     clickhouse client --database datasets --queries-file 08_the_published_picture.sql --format RawBLOB > eight.png
--
-- Two per orbit for the 2,360 orbits of the three older catalogues: the path in real space,
-- and the same orbit on the shape sphere, where a periodic solution is a closed curve on a
-- sphere with three punctures and its free group word can be read off by eye.
SELECT image
FROM three_body_pictures
WHERE orbit_id = 1 AND kind = 'shape_sphere';
