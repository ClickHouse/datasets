-- Where every asteroid is on one day, seen from above the ecliptic, solved from its orbit.
--
--     clickhouse client --database datasets --queries-file 07_the_solar_system_on_one_day.sql > belt.png
--
-- Each row holds six osculating elements at `epoch`; a position needs one more step, Kepler's
-- equation M = E - e sin E, which has no closed form. `arrayFold` runs twelve Newton iterations of
-- it per body, which is enough for every bound orbit in the table. Everything is moved to one
-- instant first - the most common `epoch`, the one JPL fits nearly all of them at - so for 94% of
-- bodies the mean-anomaly step is zero and the position is exact for the two-body orbit.
--
-- What comes out without any of it being drawn on purpose: the main belt as a ring between Mars and
-- Jupiter; the Hildas as a triangle at its outer edge, held in 3:2 resonance with Jupiter so that
-- they bunch at three points; and the two Trojan swarms 60 degrees ahead of and behind Jupiter, which
-- mark where Jupiter is without Jupiter being in the table at all. The near-Earth objects are the
-- scatter inside Mars, coloured differently. The faint circles are the orbits of Earth, Mars and
-- Jupiter, for scale.
WITH 1024 AS side, 5.9 AS extent,                -- au from the Sun to the edge of the canvas
     (SELECT topK(1)(epoch)[1] FROM jpl_sbdb_bodies) AS jd,
     side / (2 * extent) AS k,
     bodies AS
     (
         SELECT class, a, e,
                radians(i) AS ri, radians(om) AS rom, radians(w) AS rw,
                radians(ma + n * (jd - epoch)) AS m,
                -- Newton on M = E - e sin E, starting from E = M (from pi for the eccentric ones).
                arrayFold((ea, j) -> ea - (ea - e * sin(ea) - m) / (1 - e * cos(ea)),
                          range(12), if(e > 0.8, pi(), m)) AS ea
         FROM jpl_sbdb_bodies
         WHERE e < 1 AND a > 0 AND a < extent * 1.2
     ),
     points AS
     (
         SELECT class, a,
                a * (cos(ea) - e) AS px,              -- in the plane of the orbit, perihelion along x
                a * sqrt(1 - e * e) * sin(ea) AS py,
                (cos(rom) * cos(rw) - sin(rom) * sin(rw) * cos(ri)) * px
                    + (-cos(rom) * sin(rw) - sin(rom) * cos(rw) * cos(ri)) * py AS hx,
                (sin(rom) * cos(rw) + cos(rom) * sin(rw) * cos(ri)) * px
                    + (-sin(rom) * sin(rw) + cos(rom) * cos(rw) * cos(ri)) * py AS hy
         FROM bodies
     ),
     -- Colour by kind of orbit: near-Earth red, main belt blue, Hildas yellow, Trojans green, the
     -- rest grey. Colours add up per pixel. The main belt is 90% of the table, so a belt body counts
     -- for a twenty-fifth of a pixel and needs a crowd to saturate, while a single Hilda or Trojan
     -- lights its pixel on its own - otherwise the minority classes vanish under the majority. The
     -- near-Earth objects get half weight: there are 43 thousand of them on long ellipses, and at full
     -- weight they paint over everything else.
     coloured AS
     (
         SELECT hx, hy,
                multiIf(class IN ('APO', 'ATE', 'AMO', 'IEO'), (0.5, 0.12, 0.07),
                        class = 'TJN',                          (0.25, 1.0, 0.3),
                        class = 'OMB' AND a > 3.7,              (1.0, 0.85, 0.1),
                        class IN ('MBA', 'IMB', 'OMB', 'MCA'),  (0.014, 0.022, 0.04),
                                                                (0.6, 0.6, 0.7)) AS rgb
         FROM points
     ),
     pixels AS
     (
         SELECT toInt32(side / 2 + hx * k) AS x, toInt32(side / 2 - hy * k) AS y,
                sum(rgb.1) AS sr, sum(rgb.2) AS sg, sum(rgb.3) AS sb
         FROM coloured
         GROUP BY x, y
         HAVING x BETWEEN 0 AND side - 1 AND y BETWEEN 0 AND side - 1
     ),
     orbits AS
     (
         SELECT toInt32(side / 2 + au * k * cos(t / 2000 * 2 * pi())) AS x,
                toInt32(side / 2 - au * k * sin(t / 2000 * 2 * pi())) AS y
         FROM (SELECT arrayJoin([1.0, 1.524, 5.203]) AS au) ARRAY JOIN range(4000) AS t
     )
SELECT toUInt16(x) AS x, toUInt16(y) AS y,
       toUInt8(255 * least(1, sr)) AS r, toUInt8(255 * least(1, sg)) AS g, toUInt8(255 * least(1, sb)) AS b
FROM pixels
UNION ALL
SELECT toUInt16(x), toUInt16(y), 110, 110, 110 FROM orbits
UNION ALL
SELECT toUInt16(side / 2 + dx), toUInt16(side / 2 + dy), 255, 230, 120          -- the Sun
FROM (SELECT arrayJoin(range(-3, 4)) AS dx) ARRAY JOIN range(-3, 4) AS dy
SETTINGS output_format_image_width = 1024, output_format_image_height = 1024
FORMAT PNG;
