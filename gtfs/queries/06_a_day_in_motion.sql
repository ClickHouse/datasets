-- The last 24 hours of the network (or as many as the table holds) as an animation: one frame per
-- ten minutes, every vehicle a dot in the colour of its line with a faint trail of where it went
-- during those ten minutes. The server renders it as an animated PNG (APNG), which browsers and
-- GitHub play.
--
--     clickhouse client --database datasets --queries-file 06_a_day_in_motion.sql > day.png
--
-- A `t` column is what makes FORMAT PNG an animation: rows with the same `t` are one frame, and `t` is
-- in units of output_format_image_time_multiplier_seconds / ..._divisor_seconds (by default 1/60 s),
-- so `frame * 6` plays a frame every tenth of a second and the day in about fifteen seconds. The bar
-- along the bottom edge shows how far into the period each frame is.
--
-- The view is the dense core of the network, the same box as the speed map.
WITH 768 AS w, 768 AS h,
     (SELECT max(timestamp) FROM gtfs_vehicle_positions WHERE feed = 'MBTA') AS until,
     -- 24 hours, or as much as there is: a quantile rather than min(), so that one vehicle whose last
     -- report the feed kept for hours cannot stretch the animation over empty frames.
     (SELECT greatest(until - INTERVAL 1 DAY, quantile(0.001)(timestamp)) FROM gtfs_vehicle_positions
      WHERE feed = 'MBTA' AND timestamp > until - INTERVAL 1 DAY) AS since,
     toUInt32(intDiv(until - since, 600) + 1) AS frames,
     positions AS
     (
         SELECT vehicle_id, timestamp, lat, lon,
                toUInt32(intDiv(timestamp - since, 600)) AS frame,
                multiIf(route_id IN ('Red', 'Mattapan'), 1, route_id = 'Orange', 2, route_id = 'Blue', 3,
                        startsWith(route_id, 'Green'), 4, startsWith(route_id, 'CR-'), 5, startsWith(route_id, 'Boat-'), 6, 7) AS kind
         FROM gtfs_vehicle_positions
         WHERE feed = 'MBTA' AND timestamp >= since
     ),
     (SELECT (quantile(0.03)(lat), quantile(0.97)(lat), quantile(0.03)(lon), quantile(0.97)(lon)) FROM positions) AS box,
     (box.1 + box.2) / 2 AS lat_mid, (box.3 + box.4) / 2 AS lon_mid,
     cos(radians(lat_mid)) AS squeeze,
     greatest(box.2 - box.1, 1e-6) AS lat_span,
     greatest(box.4 - box.3, 1e-6) * squeeze AS lon_span,
     greatest(lat_span, lon_span * h / w) AS fit_lat,
     fit_lat * w / h / squeeze AS fit_lon,
     lat_mid + fit_lat / 2 AS lat1, lon_mid - fit_lon / 2 AS lon0,
     [(255, 75, 60), (255, 150, 30), (70, 130, 255), (40, 200, 100), (200, 90, 200), (0, 200, 230), (230, 190, 70)] AS palette,
     pixels AS
     (
         -- Trails: every report, dim.
         SELECT frame, toInt32(floor((lon - lon0) / fit_lon * w)) AS x, toInt32(floor((lat1 - lat) / fit_lat * h)) AS y,
                kind, 0.35 AS v, 0 AS layer
         FROM positions
         UNION ALL
         -- Vehicles: the last position in the frame, bright, three pixels square.
         SELECT frame, cx + dx AS x, cy + dy AS y, vehicle_kind AS kind, 1. AS v, 1 AS layer
         FROM
         (
             SELECT frame, toInt32(floor((argMax(lon, timestamp) - lon0) / fit_lon * w)) AS cx,
                    toInt32(floor((lat1 - argMax(lat, timestamp)) / fit_lat * h)) AS cy, any(kind) AS vehicle_kind
             FROM positions GROUP BY frame, vehicle_id
         )
         ARRAY JOIN [-1, 0, 1, -1, 0, 1, -1, 0, 1] AS dx, [-1, -1, -1, 0, 0, 0, 1, 1, 1] AS dy
         UNION ALL
         -- The time bar.
         SELECT f AS frame, x, toInt32(h - 1 - dy) AS y, 7 AS kind, 0.6 AS v, 2 AS layer
         -- Two ARRAY JOIN clauses, not one: arrays in a single clause are zipped, not crossed.
         FROM (SELECT arrayJoin(range(frames)) AS f) ARRAY JOIN range(toInt32((f + 1) * w / frames)) AS x ARRAY JOIN [0, 1, 2] AS dy
     )
SELECT x, y, frame * 6 AS t,
       toUInt8(palette[top_kind].1 * top_v) AS r, toUInt8(palette[top_kind].2 * top_v) AS g, toUInt8(palette[top_kind].3 * top_v) AS b
FROM
(
    -- One colour per pixel and frame: the vehicle dot over the trail.
    SELECT frame, x, y, argMax(kind, (layer, -kind)) AS top_kind, argMax(v, (layer, -kind)) AS top_v
    FROM pixels
    WHERE x >= 0 AND x < w AND y >= 0 AND y < h AND frame < frames
    GROUP BY frame, x, y
)
SETTINGS output_format_image_width = 768, output_format_image_height = 768
FORMAT PNG;
