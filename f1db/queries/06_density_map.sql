-- Where Formula One goes, drawn by the server as a PNG: every circuit that has held a race,
-- brighter where it has held more.
--
--     clickhouse client --database datasets --queries-file 06_density_map.sql > circuits.png
WITH 1200 AS w, 600 AS h,
     pts AS
     (
         SELECT c.longitude AS lon, c.latitude AS lat, count() AS races
         FROM f1db_races AS r
         INNER JOIN f1db_circuits AS c ON c.id = r.circuit_id
         GROUP BY lon, lat
     ),
     grid AS
     (
         SELECT toUInt16(least(w - 1, greatest(0, floor((lon + 180) / 360 * w)))) AS x,
                toUInt16(least(h - 1, greatest(0, floor((90 - lat) / 180 * h)))) AS y,
                sum(races) AS c
         FROM pts GROUP BY x, y
     ),
     (SELECT groupArray((x, y, c)) FROM grid) AS cells,
     (SELECT max(c) FROM grid) AS hi
SELECT toUInt16(least(w - 1, greatest(0, t.1 + d.1))) AS x,
       toUInt16(least(h - 1, greatest(0, t.2 + d.2))) AS y,
       toUInt8(least(255., 120 + 135 * pow(toFloat64(t.3) / hi, 0.4))) AS r,
       toUInt8(least(255., 60 + 90 * pow(toFloat64(t.3) / hi, 0.4))) AS g,
       toUInt8(60) AS b
FROM (SELECT arrayJoin(cells) AS t)
ARRAY JOIN [(0, 0), (1, 0), (0, 1), (1, 1)] AS d
ORDER BY y, x
FORMAT PNG
SETTINGS output_format_image_width = 1200, output_format_image_height = 600;
