-- Every police report in San Francisco since 2003, drawn by the server as a PNG: a heat map of the city.
--
--     clickhouse client --database datasets --queries-file 06_density_map.sql > density.png
--
-- The city publishes the nearest street intersection instead of the address, so three million
-- reports share about 30,000 points. One pixel per point would be a sparse grid of dots;
-- instead every point is spread over its neighbours with a Gaussian, and they add up to streets
-- and neighbourhoods. The brightness is logarithmic: the block of the Hall of Justice alone
-- has 60,000 reports, and on a linear scale it would leave the rest of the city black.
--
-- The frame is the city's own, not the bounding box of the data: some reports without a location
-- are placed at the North Pole.
WITH 1200 AS side, 9 AS radius, 3 AS sigma,
     37.768 AS lat_mid, -122.439 AS lon_mid, 0.13 AS lat_span,
     -- A degree of longitude is shorter than a degree of latitude by the cosine of the latitude.
     lat_span / cos(radians(lat_mid)) AS lon_span,
     points AS
     (
         SELECT toInt32(floor(((lon - lon_mid) / lon_span + 0.5) * side)) AS px,
                toInt32(floor(((lat_mid - lat) / lat_span + 0.5) * side)) AS py,
                count() AS c
         FROM sfpd_incidents
         WHERE lat BETWEEN 37.70 AND 37.84 AND lon BETWEEN -122.53 AND -122.35
         GROUP BY px, py
     ),
     glow AS
     (
         SELECT px + dx AS x, py + dy AS y,
                sum(c * exp(-(dx * dx + dy * dy) / (2 * sigma * sigma))) AS heat
         FROM points
         ARRAY JOIN range(-radius, radius + 1) AS dx
         ARRAY JOIN range(-radius, radius + 1) AS dy
         WHERE x BETWEEN 0 AND side - 1 AND y BETWEEN 0 AND side - 1
         GROUP BY x, y
     ),
     -- From black through purple and orange to pale yellow.
     [0, 60, 150, 225, 252, 255] AS reds,
     [0, 15, 35, 85, 180, 255] AS greens,
     [8, 95, 110, 45, 40, 210] AS blues,
     5 * least(1, log(1 + heat / 30) / log(1 + 12000 / 30)) AS v,
     least(4, toUInt8(floor(v))) AS i
SELECT x, y,
       toUInt8(reds[i + 1] + (reds[i + 2] - reds[i + 1]) * (v - i)) AS r,
       toUInt8(greens[i + 1] + (greens[i + 2] - greens[i + 1]) * (v - i)) AS g,
       toUInt8(blues[i + 1] + (blues[i + 2] - blues[i + 1]) * (v - i)) AS b
FROM glow
SETTINGS output_format_image_width = 1200, output_format_image_height = 1200
FORMAT PNG;
