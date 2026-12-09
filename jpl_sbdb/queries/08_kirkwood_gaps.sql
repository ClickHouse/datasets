-- The Kirkwood gaps: where Jupiter has emptied the belt, drawn as a density of orbits.
--
--     clickhouse client --database datasets --queries-file 08_kirkwood_gaps.sql > kirkwood.png
--
-- Across, semi-major axis from 1.6 to 5.4 au; up, inclination from 0 to 35 degrees. Each pixel counts
-- the bodies whose orbit falls in it, on a log scale through an ink-to-white ramp, because the belt
-- core holds thousands per pixel and the Trojans a handful.
--
-- The dark vertical slots are the gaps Kirkwood found in 1866 with a few dozen asteroids, sharp now
-- with a million and a half: an orbit whose period is a simple fraction of Jupiter's is kicked at the
-- same point every few laps until it is thrown out. From the left: the 4:1 resonance at 2.06 au
-- (with the Hungarias above it, too inclined for the belt), 3:1 at 2.50, 5:2 at 2.82, 7:3 at 2.96,
-- and 2:1 at 3.27 which closes the belt. Past it the same resonances do the opposite and hold bodies:
-- the Hildas in 3:2 at 3.97 au, Thule alone in 4:3 at 4.29, and the Trojans in 1:1 at 5.2.
-- The canvas is `width` and `height`, not w and h: jpl_sbdb_bodies has columns called `w` and `h`
-- (argument of perihelion, absolute magnitude), and a column beats a WITH alias of the same name.
WITH 1200 AS width, 600 AS height, 1.6 AS a0, 5.4 AS a1, 35 AS i1,
     pixels AS
     (
         SELECT toInt32((a - a0) / (a1 - a0) * width) AS x, toInt32(height - 1 - i / i1 * height) AS y, count() AS c
         FROM jpl_sbdb_bodies
         WHERE a > a0 AND a < a1 AND i < i1 AND e < 1
         GROUP BY x, y
     ),
     (SELECT log1p(max(c)) FROM pixels) AS top
-- The outer SELECT names only x, y, r, g, b on purpose: FORMAT PNG reads any column called `v` as
-- greyscale and `t` as an animation frame, so the ramp position must not reach it.
SELECT toUInt16(x) AS x, toUInt16(y) AS y, r, g, b
FROM
(
    -- level is 0 for one body and 1 for the busiest pixel; ink-blue, through orange, to white.
    SELECT x, y, pow(log1p(c) / top, 0.8) AS level,
           toUInt8(255 * least(1, 0.1 + level * 1.5)) AS r,
           toUInt8(255 * least(1, 0.03 + greatest(0, level - 0.3) * 1.6)) AS g,
           toUInt8(255 * least(1, 0.2 + greatest(0, level - 0.65) * 2.5)) AS b
    FROM pixels
    WHERE x BETWEEN 0 AND width - 1 AND y BETWEEN 0 AND height - 1
)
SETTINGS output_format_image_width = 1200, output_format_image_height = 600
FORMAT PNG;
