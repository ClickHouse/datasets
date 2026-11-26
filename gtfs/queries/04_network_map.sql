-- The MBTA network drawn from nothing but where its vehicles went in the last 24 hours. Every path
-- is a line in the colour of its route's line, and the server renders the PNG.
--
--     clickhouse client --database datasets --queries-file 04_network_map.sql > network.png
--
-- Consecutive reports of a vehicle are joined into a line, so a route is drawn continuously rather
-- than as a dot every fifteen seconds. A pair further apart than two minutes or three kilometres, or
-- implying more than 40 m/s, is not joined: the vehicle dropped out of the feed, or its position
-- jumped, and a straight line between the two would cross the map.
--
-- Each pixel takes the colour of the most prominent service seen in it - rapid transit over commuter
-- rail, commuter rail over ferries, ferries over buses - because buses report far more positions than
-- trains and would otherwise paint over the subway wherever the two share a street. Brightness follows
-- how often the pixel was passed, against the 99.5th percentile and with a floor, so a line run once
-- is still visible. The canvas is fitted to the data and padded rather than stretched, with the
-- longitude scaled by cos(latitude) so the map is not sheared.
WITH 1024 AS w, 1024 AS h,
     (SELECT max(timestamp) FROM gtfs_vehicle_positions WHERE feed = 'MBTA') AS until,
     positions AS
     (
         SELECT vehicle_id, timestamp, lat, lon,
                multiIf(route_id IN ('Red', 'Mattapan'), 1, route_id = 'Orange', 2, route_id = 'Blue', 3,
                        startsWith(route_id, 'Green'), 4, startsWith(route_id, 'CR-'), 5, startsWith(route_id, 'Boat-'), 6, 7) AS kind
         FROM gtfs_vehicle_positions
         WHERE feed = 'MBTA' AND timestamp > until - INTERVAL 1 DAY
     ),
     (SELECT (min(lat), max(lat), min(lon), max(lon)) FROM positions) AS box,
     (box.1 + box.2) / 2 AS lat_mid, (box.3 + box.4) / 2 AS lon_mid,
     cos(radians(lat_mid)) AS squeeze,
     greatest(box.2 - box.1, 1e-6) * 1.04 AS lat_span,
     greatest(box.4 - box.3, 1e-6) * 1.04 * squeeze AS lon_span,
     greatest(lat_span, lon_span * h / w) AS fit_lat,
     fit_lat * w / h / squeeze AS fit_lon,
     lat_mid + fit_lat / 2 AS lat1, lon_mid - fit_lon / 2 AS lon0,
     segments AS
     (
         SELECT kind, (lon - lon0) / fit_lon * w AS px, (lat1 - lat) / fit_lat * h AS py,
                (next_lon - lon0) / fit_lon * w AS qx, (lat1 - next_lat) / fit_lat * h AS qy,
                greatest(1, toUInt32(ceil(greatest(abs(qx - px), abs(qy - py))))) AS steps
         FROM
         (
             SELECT kind, lat, lon, timestamp,
                    leadInFrame(lat) OVER v AS next_lat, leadInFrame(lon) OVER v AS next_lon,
                    leadInFrame(timestamp) OVER v AS next_timestamp
             FROM positions
             WINDOW v AS (PARTITION BY vehicle_id ORDER BY timestamp ROWS BETWEEN CURRENT ROW AND 1 FOLLOWING)
         )
         -- The last report of each vehicle has no successor; leadInFrame gives it the defaults.
         WHERE next_timestamp > timestamp AND next_timestamp - timestamp <= 120
           AND geoDistance(lon, lat, next_lon, next_lat) <= least(3000, 40 * (next_timestamp - timestamp))
     ),
     grid AS
     (
         SELECT toUInt16(least(w - 1, greatest(0, floor(px + (qx - px) * i / steps)))) AS x,
                toUInt16(least(h - 1, greatest(0, floor(py + (qy - py) * i / steps)))) AS y,
                min(kind) AS k, count() AS c
         FROM segments ARRAY JOIN range(steps) AS i
         GROUP BY x, y
     ),
     -- Collected into one array so the grid is built once: a WITH subquery is inlined, and reading it
     -- twice - for the cells and for the percentile - would compute it twice.
     cells AS (SELECT groupArray((x, y, k, c)) AS a, quantile(0.995)(c) AS top FROM grid),
     -- Red, Orange, Blue, Green, commuter rail, ferry, bus: the MBTA's line colours, lightened to read
     -- on black.
     [(255, 75, 60), (255, 150, 30), (70, 130, 255), (40, 200, 100), (200, 90, 200), (0, 200, 230), (230, 190, 70)] AS palette
SELECT p.1 AS x, p.2 AS y,
       toUInt8(palette[p.3].1 * v) AS r, toUInt8(palette[p.3].2 * v) AS g, toUInt8(palette[p.3].3 * v) AS b
FROM (SELECT arrayJoin(a) AS p, 0.4 + 0.6 * pow(least(1., p.4 / top), 0.5) AS v FROM cells)
SETTINGS output_format_image_width = 1024, output_format_image_height = 1024
FORMAT PNG;
