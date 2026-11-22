-- Where goals come from, drawn by the server as a PNG: every shot that scored, placed on the
-- attacking half of the pitch.
--
--     clickhouse client --database datasets --queries-file 04_shot_map.sql > goals.png
--
-- The pitch is normalised to 0-100 from the shooter's point of view, so x = 100 is always the
-- goal being attacked and both teams' shots land in the same place.
WITH 101 AS goal_tag, 700 AS w, 450 AS h,
     grid AS
     (
         SELECT toUInt16(least(w - 1, greatest(0, floor(start_x / 100 * w)))) AS x,
                toUInt16(least(h - 1, greatest(0, floor((100 - start_y) / 100 * h)))) AS y,
                count() AS c
         FROM soccer_events
         WHERE has(tags, goal_tag) AND start_x >= 0 AND start_y >= 0
         GROUP BY x, y
     ),
     (SELECT groupArray((x, y, c)) FROM grid) AS cells,
     (SELECT max(c) FROM grid) AS hi
SELECT toUInt16(least(w - 1, greatest(0, t.1 + d.1))) AS x,
       toUInt16(least(h - 1, greatest(0, t.2 + d.2))) AS y,
       -- A floor under the brightness: most pixels hold one goal, and scaled against the
       -- busiest spot in the six-yard box they would all be black.
       toUInt8(least(255., 120 + 135 * pow(toFloat64(t.3) / hi, 0.4))) AS r,
       toUInt8(least(255., 140 + 115 * pow(toFloat64(t.3) / hi, 0.4))) AS g,
       toUInt8(110) AS b
FROM (SELECT arrayJoin(cells) AS t)
ARRAY JOIN [(0, 0), (1, 0), (0, 1), (1, 1)] AS d
ORDER BY y, x
FORMAT PNG
SETTINGS output_format_image_width = 700, output_format_image_height = 450;
