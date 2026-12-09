-- Every spacecraft's path through the inner solar system, drawn from above the ecliptic.
--
--     clickhouse client --database datasets --queries-file 07_every_journey.sql > journeys.png
--
-- Every trajectory at once, out to 6 au, each in its own colour - a hue hashed from the spkid,
-- so a craft keeps its colour from run to run. Daily samples are a dotted line at this scale (a
-- cruise moves a pixel or two a day), so each consecutive pair is joined with `leadInFrame` over a
-- window partitioned by craft, which cannot join the end of one journey to the start of the next.
--
-- Nothing but spacecraft is drawn, and the planets appear anyway: the bright rings at 0.72, 1 and
-- 1.52 au are Venus, Earth and Mars, traced by everything that went to them and stayed - orbiters,
-- and the observatories that trail or lead the Earth. Jupiter's ring at 5.2 au is the Galileo and
-- Juno orbiters, wobbling with their loops around it. The arcs between are transfers, and the kinks
-- in them are gravity assists. The long thin ellipse reaching out to Jupiter's distance is Ulysses,
-- whose orbit stands nearly upright over the Sun's poles and so is seen here almost edge-on.
-- Positions are relative to the barycentre, which the Sun circles by about its own radius, so the
-- rings are very slightly blurred - that is real.
WITH 1024 AS side, 6.0 AS extent, 4 AS fill,
     1.495978707e8 AS au,
     side / (2 * extent * au) AS k
SELECT toUInt16(side / 2 + k * (px + (qx - px) * f / fill)) AS x,
       toUInt16(side / 2 - k * (py + (qy - py) * f / fill)) AS y,
       -- Three sines a third of a turn apart make a hue wheel; the floor keeps it off black.
       toUInt8(110 + 145 * (0.5 + 0.5 * sin(hue))) AS r,
       toUInt8(110 + 145 * (0.5 + 0.5 * sin(hue + 2.094))) AS g,
       toUInt8(110 + 145 * (0.5 + 0.5 * sin(hue + 4.189))) AS b
FROM
(
    SELECT spkid, time, x AS px, y AS py,
           leadInFrame(x) OVER w AS qx,
           leadInFrame(y) OVER w AS qy,
           count() OVER w AS pair,                   -- 1 on the last row of a craft: nothing follows
           (cityHash64(spkid) % 1000) / 1000 * 2 * pi() AS hue
    FROM jpl_horizons_vectors
    -- Not the 17 '(simulation)' entries: hypothetical impactors from planetary-defence exercises,
    -- which Horizons lists among the spacecraft but which never flew.
    WHERE spkid NOT IN (SELECT spkid FROM jpl_horizons_spacecraft WHERE name LIKE '%(simulation)')
    WINDOW w AS (PARTITION BY spkid ORDER BY time ASC ROWS BETWEEN CURRENT ROW AND 1 FOLLOWING)
)
ARRAY JOIN range(fill) AS f
WHERE pair = 2
  AND abs(px) < extent * au AND abs(py) < extent * au
  AND abs(qx) < extent * au AND abs(qy) < extent * au
SETTINGS output_format_image_width = 1024, output_format_image_height = 1024
FORMAT PNG;
