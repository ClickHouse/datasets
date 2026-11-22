-- Sixty-four orbits on one sheet, eight by eight.
--
--     clickhouse client --database datasets --queries-file 07_contact_sheet.sql > sheet.png
--
-- Same drawing as 06, but each orbit is fitted to its own 128-pixel cell instead of the whole
-- canvas, so sixty-four quite different-looking solutions can be compared at a glance. The
-- selection is the first sixty-four of the equal-mass family, which is as close as this gets
-- to a tour of the topological zoo - the figure-eight is the top left.
--
-- `box` carries the per-cell scale as well as the bounding box: the smaller of the two ratios,
-- so an orbit that is wide and flat fits in both directions instead of running into its
-- neighbour.
WITH 8 AS cols, 128 AS cell, 10 AS margin, 12 AS fill,
     box AS (
         SELECT orbit_id,
                orbit_id - 1 AS seat,
                min(x) AS x0, max(x) AS x1, min(y) AS y0, max(y) AS y1,
                least((cell - 2 * margin) / nullIf(x1 - x0, 0),
                      (cell - 2 * margin) / nullIf(y1 - y0, 0)) AS k
         FROM three_body_trajectories
         WHERE orbit_id <= 64
         GROUP BY orbit_id
     )
SELECT toUInt16((b.seat % cols) * cell + margin
                + b.k * (p.px + (p.qx - p.px) * f / fill - b.x0)) AS x,
       toUInt16(intDiv(b.seat, cols) * cell + cell - margin
                - b.k * (p.py + (p.qy - p.py) * f / fill - b.y0)) AS y,
       toUInt8(if(p.body = 1, 255, 40)) AS r,
       toUInt8(if(p.body = 2, 255, 40)) AS g,
       toUInt8(if(p.body = 3, 255, 40)) AS b
FROM (
    SELECT orbit_id, body, step, x AS px, y AS py,
           leadInFrame(x) OVER w AS qx,
           leadInFrame(y) OVER w AS qy
    FROM three_body_trajectories
    WHERE orbit_id <= 64 AND step < 1024
    WINDOW w AS (PARTITION BY orbit_id, body ORDER BY step ASC ROWS BETWEEN CURRENT ROW AND 1 FOLLOWING)
) AS p
INNER JOIN box AS b ON b.orbit_id = p.orbit_id
ARRAY JOIN range(fill) AS f
FORMAT PNG;
