-- Every active satellite's orbit, seen from above the North Pole.
--
--     clickhouse client --database datasets --queries-file 08_from_above_the_pole.sql > orbits.png
--
-- Each orbit is drawn whole as an ellipse from its latest element set: semi-major axis from the mean
-- motion by Kepler's third law, shape from the eccentricity, orientation from the node and the
-- argument of perigee, then projected onto the equatorial plane. Strictly these are SGP4 mean
-- elements and drawing them as a Kepler ellipse is the approximation the README warns against - but
-- that warning is about where a satellite is along its orbit, off by kilometres, and this picture
-- is the shape of the orbit, off by less than a pixel.
--
-- Brightness is how many orbits cross a pixel, on a log scale. The low-orbit swarm - nine in ten of
-- these - is the white rim pressed against the Earth: at this scale 550 km is eleven pixels. The
-- Earth hides the halves of orbits that pass under the southern hemisphere - but the northern halves
-- pass in front of it, and there are enough of those, at every inclination from 43 to 98 degrees,
-- that barely a pixel of the Earth is left uncovered. The disc in the middle is all orbits. Out from it: the navigation constellations as rings at 20 to 23 thousand km
-- altitude (GPS, GLONASS, Galileo, BeiDou), the long Molniya and Tundra ellipses reaching to one
-- side, the transfer orbits of things that never finished circularising, and the geostationary ring
-- at 35,786 km, a single bright circle because everything in it shares one orbit.
WITH 1024 AS side, 46000 AS extent,          -- km from the Earth's centre to the edge of the canvas
     6378.137 AS earth,
     side / (2 * extent) AS k,
     orbits AS
     (
         SELECT norad_cat_id,
                pow(398600.4418 / pow(argMax(mean_motion, epoch) * 2 * pi() / 86400, 2), 1 / 3) AS sma,
                argMax(eccentricity, epoch) AS ecc,
                radians(argMax(inclination, epoch)) AS ri,
                radians(argMax(ra_of_asc_node, epoch)) AS rom,
                radians(argMax(arg_of_pericenter, epoch)) AS rw
         FROM celestrak_gp
         GROUP BY norad_cat_id
     ),
     points AS
     (
         -- One sample per ~15 km of semi-major axis: 460 points round a low orbit, 2,800 round
         -- the geostationary one, so every ellipse is drawn as a line rather than dots.
         SELECT norad_cat_id, sma, ecc, ri, rom, rw,
                j / toUInt32(sma / 15) * 2 * pi() AS ea,               -- eccentric anomaly
                sma * (cos(ea) - ecc) AS px,
                sma * sqrt(1 - ecc * ecc) * sin(ea) AS py,
                (cos(rom) * cos(rw) - sin(rom) * sin(rw) * cos(ri)) * px
                    + (-cos(rom) * sin(rw) - sin(rom) * cos(rw) * cos(ri)) * py AS ex,
                (sin(rom) * cos(rw) + cos(rom) * sin(rw) * cos(ri)) * px
                    + (-sin(rom) * sin(rw) + cos(rom) * cos(rw) * cos(ri)) * py AS ey,
                sin(rw) * sin(ri) * px + cos(rw) * sin(ri) * py AS ez
         FROM orbits
         ARRAY JOIN range(toUInt32(sma / 15)) AS j
         WHERE ecc < 1 AND sma > earth
     ),
     -- The view is from above the North Pole, so the Earth hides whatever passes behind it: a point
     -- over the disc is visible only if it is above the northern hemisphere's surface.
     visible AS
     (
         SELECT * FROM points
         WHERE ex * ex + ey * ey >= earth * earth OR ez > sqrt(earth * earth - ex * ex - ey * ey)
     ),
     pixels AS
     (
         SELECT toInt32(side / 2 + ex * k) AS x, toInt32(side / 2 - ey * k) AS y,
                uniqExact(norad_cat_id) AS c                -- orbits through the pixel, not samples
         FROM visible
         GROUP BY x, y
         HAVING x BETWEEN 0 AND side - 1 AND y BETWEEN 0 AND side - 1
     ),
     (SELECT log1p(max(c)) FROM pixels) AS top
-- The outer SELECT names only the columns FORMAT PNG accepts; anything else is an error.
SELECT toUInt16(x) AS x, toUInt16(y) AS y, r, g, b
FROM
(
    -- level is 0.35 for a single orbit and 1 for the busiest pixel: amber to white.
    SELECT x, y, 0.35 + 0.65 * log1p(c) / top AS level,
           toUInt8(255 * least(1, level * 1.3)) AS r,
           toUInt8(255 * least(1, level * 1.05)) AS g,
           toUInt8(255 * least(1, greatest(0, level - 0.45) * 1.8)) AS b
    FROM pixels
)
SETTINGS output_format_image_width = 1024, output_format_image_height = 1024
FORMAT PNG;
