-- New satellites climbing from where their rocket left them to the shell they were built for.
-- Only this table can draw it: CelesTrak keeps no history.
--
-- Drawn are the satellites launched in the archive's window or in the two months before it.
--
--     clickhouse client --database datasets --queries-file 09_climbing_into_the_shells.sql > climbing.png
--
-- Across, time from when continuous collection began (2026-11-01) to now; up, altitude from 150
-- to 1,250 km, derived from each element set's mean motion as in query 03. One line per object, one
-- colour per launch (a hue hashed from the international designator's launch part, e.g. 2026-232),
-- consecutive days joined with `leadInFrame` so that a line is a line.
--
-- A launch appears as a bundle of lines that starts low and fans upward, one satellite at a time,
-- because each raises itself on electric propulsion over weeks. The pink and blue bundles at the
-- bottom are Starlink, released at 270-350 km and climbing to 450-475. The bundles at the top are
-- the two Chinese constellations, higher and slower: Qianfan from 800 km towards 900-1,070, Guowang
-- (Hulianwang) from about 1,050 to 1,150. The level lines are what went straight to station or is
-- waiting there - the Kuiper batch of 24 November, for one, has stayed at about 450 km - and a
-- line bending down is a satellite that did not make it.
WITH 1200 AS width, 720 AS height, 150 AS alt0, 1250 AS alt1, 40 AS fill,
     -- From the 2nd percentile of epoch rather than the minimum: continuous collection began on
     -- 2026-11-01, and the few sets older than that are one snapshot from 2026-09-29 plus objects
     -- whose elements had not been refreshed for weeks - a minimum would stretch the axis over them.
     (SELECT (quantile(0.02)(epoch), max(epoch)) FROM celestrak_gp) AS span,
     toFloat64(toUnixTimestamp(span.1)) AS t0,
     toFloat64(toUnixTimestamp(span.2)) AS t1,
     launched AS
     (
         SELECT norad_cat_id, substring(object_id, 1, 8) AS launch
         FROM celestrak_satcat
         -- Launched up to 60 days before the window opens, so batches still climbing count too.
         WHERE launch_date >= toDate32(span.1) - 60
     ),
     sets AS
     (
         -- One point per object per day, the median of that day's sets. An object gets several sets
         -- a day and their mean motions scatter by a few km of altitude, which joined raw draws a
         -- hatched band instead of a line.
         SELECT g.norad_cat_id, any(l.launch) AS launch,
                toUnixTimestamp(toStartOfDay(g.epoch)) + 43200 AS t,
                median(pow(398600.4418 / pow(g.mean_motion * 2 * pi() / 86400, 2), 1 / 3) - 6378.137) AS alt
         FROM celestrak_gp AS g FINAL
         INNER JOIN launched AS l USING (norad_cat_id)
         WHERE g.epoch >= span.1
         GROUP BY g.norad_cat_id, t
     )
SELECT toUInt16(width * ((pt + (qt - pt) * f / fill) - t0) / (t1 - t0)) AS x,
       toUInt16(height - 1 - height * ((pa + (qa - pa) * f / fill) - alt0) / (alt1 - alt0)) AS y,
       toUInt8(120 + 135 * (0.5 + 0.5 * sin(hue))) AS r,
       toUInt8(120 + 135 * (0.5 + 0.5 * sin(hue + 2.094))) AS g,
       toUInt8(120 + 135 * (0.5 + 0.5 * sin(hue + 4.189))) AS b
FROM
(
    SELECT t AS pt, alt AS pa,
           leadInFrame(t) OVER w AS qt,
           leadInFrame(alt) OVER w AS qa,
           count() OVER w AS pair,                  -- 1 on an object's last set: nothing follows
           (cityHash64(launch) % 1000) / 1000 * 2 * pi() AS hue
    FROM sets
    WINDOW w AS (PARTITION BY norad_cat_id ORDER BY t ASC ROWS BETWEEN CURRENT ROW AND 1 FOLLOWING)
)
ARRAY JOIN range(fill) AS f
WHERE pair = 2 AND pa BETWEEN alt0 AND alt1 AND qa BETWEEN alt0 AND alt1
SETTINGS output_format_image_width = 1200, output_format_image_height = 720
FORMAT PNG;
