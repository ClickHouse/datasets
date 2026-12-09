-- Low Earth orbit as it is arranged: altitude across, inclination up, one dot per object.
--
--     clickhouse client --database datasets --queries-file 07_the_shells.sql > shells.png
--
-- Everything still in orbit according to the catalog - payloads, rocket bodies and debris, not just
-- the active satellites celestrak_gp collects - placed at its mean altitude (halfway between apogee
-- and perigee) from 200 km on the left to 1,500 km on the right, and its inclination from 0 at the
-- bottom to 105 degrees at the top. Payloads are white, rocket bodies orange, debris red, unknown
-- grey. The faint guides are every 100 km.
--
-- The tight white knots are the megaconstellations, each a shell at one altitude and inclination:
-- Starlink at 43, 53, 70 and 97.6 degrees between 340 and 560 km, OneWeb's polar shell at 1,200 km
-- and 87.9 degrees. The slanting band across the top is sun-synchronous orbit, whose inclination
-- must rise with altitude for the plane to keep pace with the Sun - the one place where altitude and
-- inclination are tied by physics rather than by mission design. The red clouds are debris still
-- sitting near where its parents broke up, around 800 km: Fengyun-1C at 98.6 degrees, Cosmos 2251 at
-- 74 and Iridium 33 at 86.4.
WITH 1300 AS width, 780 AS height, 2 AS cell, 200 AS alt0, 1500 AS alt1, 105 AS inc1,
     pixels AS
     (
         SELECT toInt32(((apogee + perigee) / 2 - alt0) / (alt1 - alt0) * width / cell) AS cx,
                toInt32((height - 1 - inclination / inc1 * height) / cell) AS cy,
                -- Additive, so a shell of a thousand payloads glows and a lone fragment is a dot.
                sum(multiIf(object_type = 'PAY', 0.6, object_type = 'R/B', 0.9, object_type = 'DEB', 0.9, 0.5)) AS sr,
                sum(multiIf(object_type = 'PAY', 0.6, object_type = 'R/B', 0.5, object_type = 'DEB', 0.15, 0.5)) AS sg,
                sum(multiIf(object_type = 'PAY', 0.6, object_type = 'R/B', 0.1, object_type = 'DEB', 0.1, 0.5)) AS sb
         FROM celestrak_satcat
         WHERE decay_date = toDate32('1970-01-01')     -- the catalog's "not decayed"
           AND orbit_center = 'EA' AND perigee > 0
         GROUP BY cx, cy
     ),
     guides AS
     (
         SELECT toInt32((km - alt0) / (alt1 - alt0) * width) AS x, toInt32(y) AS y
         FROM (SELECT arrayJoin(range(300, 1500, 100)) AS km) ARRAY JOIN range(0, height, 4) AS y
     )
-- Each cell is drawn as a 2 x 2 block: at one pixel an object a dot, and 35 thousand dots on a
-- million pixels read as an empty frame.
SELECT toUInt16(cx * cell + dx) AS x, toUInt16(cy * cell + dy) AS y,
       toUInt8(255 * least(1, sr)) AS r, toUInt8(255 * least(1, sg)) AS g, toUInt8(255 * least(1, sb)) AS b
FROM pixels
ARRAY JOIN [0, 1, 0, 1] AS dx, [0, 0, 1, 1] AS dy
WHERE x BETWEEN 0 AND width - 1 AND y BETWEEN 0 AND height - 1
UNION ALL
SELECT toUInt16(x), toUInt16(y), 45, 45, 60 FROM guides
SETTINGS output_format_image_width = 1300, output_format_image_height = 780
FORMAT PNG;
