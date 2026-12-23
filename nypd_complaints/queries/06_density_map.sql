-- Every crime reported in New York City since 2006, drawn by the server as a PNG: a heat map of the five boroughs.
--
--     clickhouse client --database datasets --queries-file 06_density_map.sql > density.png
--
-- The police move every complaint to the nearest street corner or the middle of the block, so ten
-- million of them share about 200,000 points. One pixel per point would be a sparse grid of
-- dots; instead every point is spread over its neighbours with a Gaussian, and they add up to
-- streets and neighbourhoods. The brightness is logarithmic: Macy's at Herald Square alone has
-- 29,000 complaints, and on a linear scale it would leave the rest of the city black.
--
-- The frame is the city's own, not the bounding box of the data: a few complaints have the
-- latitude repeated in place of the longitude, which puts them in Central Asia.
WITH 1200 AS side, 4 AS radius, 1.5 AS sigma,
     40.705 AS lat_mid, -73.978 AS lon_mid, 0.44 AS lat_span,
     -- A degree of longitude is shorter than a degree of latitude by the cosine of the latitude.
     lat_span / cos(radians(lat_mid)) AS lon_span,
     points AS
     (
         SELECT toInt32(floor(((Longitude - lon_mid) / lon_span + 0.5) * side)) AS px,
                toInt32(floor(((lat_mid - Latitude) / lat_span + 0.5) * side)) AS py,
                count() AS c
         FROM nypd_complaints
         WHERE Latitude BETWEEN 40.48 AND 40.93 AND Longitude BETWEEN -74.27 AND -73.68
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
     5 * least(1, log(1 + heat / 15) / log(1 + 6000 / 15)) AS v,
     least(4, toUInt8(floor(v))) AS i
SELECT x, y,
       toUInt8(reds[i + 1] + (reds[i + 2] - reds[i + 1]) * (v - i)) AS r,
       toUInt8(greens[i + 1] + (greens[i + 2] - greens[i + 1]) * (v - i)) AS g,
       toUInt8(blues[i + 1] + (blues[i + 2] - blues[i + 1]) * (v - i)) AS b
FROM glow
SETTINGS output_format_image_width = 1200, output_format_image_height = 1200
FORMAT PNG;
