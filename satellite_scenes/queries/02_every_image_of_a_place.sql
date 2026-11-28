-- Every image the three archives made of one place in the last 30 days - what watched.earth calls
-- "watched": a real image of this place, from a pass, in a public archive. Palm Jumeirah, Dubai.
--
-- The bbox comparison is the cheap prefilter: the minmax indexes on west/east/south/north let it
-- skip most of each table (on Sentinel-2 it reads ~120 thousand of 45 million rows). Then
-- pointInPolygon asks whether the place is inside the footprint itself, which a bbox does not
-- tell you - a Sentinel-1 swath is a tilted strip whose bbox is partly empty. A footprint is a
-- MultiPolygon, so arrayExists asks each of its polygons.
WITH 55.139 AS lon, 25.1124 AS lat
SELECT * FROM
(
    SELECT datetime, platform, 'optical' AS kind, id, round(cloud_cover, 1) AS cloud_cover
    FROM satellite_scenes_sentinel2_l2a
    WHERE west <= lon AND east >= lon AND south <= lat AND north >= lat
      AND datetime >= now() - INTERVAL 30 DAY
      AND arrayExists(p -> pointInPolygon((lon, lat), p[1]), footprint)
    UNION ALL
    SELECT datetime, platform, 'optical', id, round(cloud_cover, 1)
    FROM satellite_scenes_landsat_c2_l2
    WHERE west <= lon AND east >= lon AND south <= lat AND north >= lat
      AND datetime >= now() - INTERVAL 30 DAY
      AND arrayExists(p -> pointInPolygon((lon, lat), p[1]), footprint)
    UNION ALL
    SELECT datetime, platform, 'radar', id, NULL
    FROM satellite_scenes_sentinel1_grd
    WHERE west <= lon AND east >= lon AND south <= lat AND north >= lat
      AND datetime >= now() - INTERVAL 30 DAY
      AND arrayExists(p -> pointInPolygon((lon, lat), p[1]), footprint)
)
ORDER BY datetime DESC;
