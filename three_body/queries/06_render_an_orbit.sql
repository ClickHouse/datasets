-- Draw one orbit, straight out of the trajectory table.
--
--     clickhouse client --database datasets --queries-file 06_render_an_orbit.sql > figure-eight.png
--
-- FORMAT PNG wants columns named x, y and r, g, b on a fixed 1024 x 1024 canvas, so the work
-- is fitting the orbit to it: find the bounding box of all three paths, scale to the shorter
-- side so the aspect ratio survives, and centre.
--
-- 1,025 samples a body is a dotted line at this size, so each consecutive pair is filled in
-- with 24 interpolated points. `leadInFrame` over a window partitioned by body is what reaches
-- the next sample - partitioned, so the last point of one body does not join to the first
-- point of the next, which is also why the last step can simply be dropped.
--
-- One colour a body: red, green, blue. The figure-eight comes out entirely blue, and that is
-- the right answer rather than a bug - it is a *choreography*, meaning all three bodies travel
-- the same closed curve a third of a period apart, so the three paths land on the same pixels
-- and the last one drawn wins. Change `target` to 5 for an orbit where the three curves are
-- genuinely different, or see the contact sheet in 07.
WITH 1 AS target,                                -- orbit_id; 1 is the figure-eight
     1024 AS side, 40 AS margin, 24 AS fill,
     bounds AS (
         SELECT min(x) AS x0, max(x) AS x1, min(y) AS y0, max(y) AS y1
         FROM three_body_trajectories WHERE orbit_id = target
     ),
     (SELECT least((side - 2 * margin) / (x1 - x0), (side - 2 * margin) / (y1 - y0)) FROM bounds) AS k,
     (SELECT (side - k * (x1 + x0)) / 2 FROM bounds) AS cx,
     (SELECT (side - k * (y1 + y0)) / 2 FROM bounds) AS cy
SELECT toUInt16(k * (px + (qx - px) * f / fill) + cx) AS x,
       -- The canvas counts y downwards and mathematics counts it upwards.
       toUInt16(side - (k * (py + (qy - py) * f / fill) + cy)) AS y,
       toUInt8(if(body = 1, 255, 40)) AS r,
       toUInt8(if(body = 2, 255, 40)) AS g,
       toUInt8(if(body = 3, 255, 40)) AS b
FROM (
    SELECT body, step, x AS px, y AS py,
           leadInFrame(x) OVER w AS qx,
           leadInFrame(y) OVER w AS qy
    FROM three_body_trajectories
    WHERE orbit_id = target
    WINDOW w AS (PARTITION BY body ORDER BY step ASC ROWS BETWEEN CURRENT ROW AND 1 FOLLOWING)
)
ARRAY JOIN range(fill) AS f
WHERE step < 1024
FORMAT PNG;
