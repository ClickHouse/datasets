-- Where the traffic is slow: the median speed of the buses, trains and ferries through every pixel of
-- central Boston over the last 24 hours, from red (crawling) through yellow to green (over 50 km/h),
-- rendered by the server as a PNG.
--
--     clickhouse client --database datasets --queries-file 05_speed_map.sql > speed.png
--
-- The feed's own `speed` is NULL for most buses, so the speed is measured instead: the distance
-- between two consecutive reports of a vehicle over the time between them. Each such segment is
-- drawn as a line, and every pixel it crosses gets its speed. Pairs further apart than two minutes or
-- three kilometres are skipped - the vehicle left the feed in between - and so are pairs implying
-- more than 40 m/s, which no MBTA vehicle reaches: a jump in the position. Stops, signals and
-- layovers all count, which is the point: this is the speed a passenger gets, not the speed limit.
--
-- The view is the box holding the middle 94% of all reports (3rd to 97th percentile of each
-- coordinate), which is the dense core of the network; the commuter rail lines run off its edges.
WITH 1024 AS w, 1024 AS h,
     (SELECT max(timestamp) FROM gtfs_vehicle_positions WHERE feed = 'MBTA') AS until,
     positions AS
     (
         SELECT vehicle_id, timestamp, lat, lon
         FROM gtfs_vehicle_positions
         WHERE feed = 'MBTA' AND timestamp > until - INTERVAL 1 DAY
     ),
     (SELECT (quantile(0.03)(lat), quantile(0.97)(lat), quantile(0.03)(lon), quantile(0.97)(lon)) FROM positions) AS box,
     (box.1 + box.2) / 2 AS lat_mid, (box.3 + box.4) / 2 AS lon_mid,
     cos(radians(lat_mid)) AS squeeze,
     greatest(box.2 - box.1, 1e-6) AS lat_span,
     greatest(box.4 - box.3, 1e-6) * squeeze AS lon_span,
     greatest(lat_span, lon_span * h / w) AS fit_lat,
     fit_lat * w / h / squeeze AS fit_lon,
     lat_mid + fit_lat / 2 AS lat1, lon_mid - fit_lon / 2 AS lon0,
     segments AS
     (
         SELECT geoDistance(lon, lat, next_lon, next_lat) / (next_timestamp - timestamp) AS mps,
                (lon - lon0) / fit_lon * w AS px, (lat1 - lat) / fit_lat * h AS py,
                (next_lon - lon0) / fit_lon * w AS qx, (lat1 - next_lat) / fit_lat * h AS qy,
                greatest(1, toUInt32(ceil(greatest(abs(qx - px), abs(qy - py))))) AS steps
         FROM
         (
             SELECT lat, lon, timestamp,
                    leadInFrame(lat) OVER v AS next_lat, leadInFrame(lon) OVER v AS next_lon,
                    leadInFrame(timestamp) OVER v AS next_timestamp
             FROM positions
             WINDOW v AS (PARTITION BY vehicle_id ORDER BY timestamp ROWS BETWEEN CURRENT ROW AND 1 FOLLOWING)
         )
         WHERE next_timestamp > timestamp AND next_timestamp - timestamp <= 120
           AND geoDistance(lon, lat, next_lon, next_lat) <= least(3000, 40 * (next_timestamp - timestamp))
     )
SELECT x, y,
       -- 0 m/s red, 7 m/s (25 km/h) yellow, 14 m/s (50 km/h) and above green.
       toUInt8(255 * least(1., 2. - s / 7.)) AS r,
       toUInt8(255 * least(1., s / 7.) * 0.85) AS g,
       toUInt8(40) AS b
FROM
(
    SELECT toInt32(floor(px + (qx - px) * i / steps)) AS x, toInt32(floor(py + (qy - py) * i / steps)) AS y,
           least(14., median(mps)) AS s
    FROM segments ARRAY JOIN range(steps) AS i
    WHERE x >= 0 AND x < w AND y >= 0 AND y < h
    GROUP BY x, y
)
SETTINGS output_format_image_width = 1024, output_format_image_height = 1024
FORMAT PNG;
