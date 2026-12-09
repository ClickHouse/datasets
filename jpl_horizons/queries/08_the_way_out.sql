-- The whole of it, Mariner 2 to Voyager 1, on one canvas: distance from the Sun on a log scale.
--
--     clickhouse client --database datasets --queries-file 08_the_way_out.sql > the_way_out.png
--
-- The journeys span three orders of magnitude - Venus at 0.7 au, Voyager 1 at 173 - so a linear
-- picture is either all Voyager or all inner planets. Here each point keeps its direction from the
-- barycentre and its distance is replaced by log(1 + r / 0.5 au), scaled so 180 au reaches the edge.
-- Circles stay circles; spirals bend. The faint grey rings are 1, 5.2 (Jupiter), 9.5 (Saturn),
-- 19 (Uranus), 30 (Neptune) and 100 au.
--
-- The five long rays are everything that has left: Pioneer 10 and 11, Voyager 1 and 2, New Horizons.
-- Each kinks where it met a giant planet - Voyager 2 four times. Colour is the date of the point,
-- deep blue in the 1960s to white in the 2020s, so a ray pales as it goes: Pioneer 10's, the one
-- leaving alone towards the top, is the bluest because it was furthest out earliest.
WITH 1024 AS side, 1.495978707e8 AS au, 0.5 AS r0, 180 AS rmax, 4 AS fill,
     (side / 2 - 8) / log1p(rmax / r0) AS k,
     -- The same mapping for the grey rings, which are drawn as points at a fixed radius.
     rings AS
     (
         SELECT toUInt16(side / 2 + k * log1p(ring / r0) * cos(t / 4000 * 2 * pi())) AS x,
                toUInt16(side / 2 - k * log1p(ring / r0) * sin(t / 4000 * 2 * pi())) AS y
         FROM (SELECT arrayJoin([1, 5.2, 9.5, 19.2, 30.1, 100]) AS ring) ARRAY JOIN range(4000) AS t
     )
SELECT x, y, r, g, b
FROM
(
    SELECT toUInt16(side / 2 + k * log1p(rr / r0) * cos(phi)) AS x,
           toUInt16(side / 2 - k * log1p(rr / r0) * sin(phi)) AS y,
           -- age is 0 in 1962 and 1 now: deep blue to white
           toUInt8(60 + 195 * age) AS r, toUInt8(110 + 145 * age) AS g, 255 AS b
    FROM
    (
        SELECT px + (qx - px) * f / fill AS ix, py + (qy - py) * f / fill AS iy,
               sqrt(ix * ix + iy * iy) / au AS rr, atan2(iy, ix) AS phi,
               (toYear(time) - 1962) / (2026 - 1962) AS age
        FROM
        (
            SELECT time, x AS px, y AS py,
                   leadInFrame(x) OVER w AS qx,
                   leadInFrame(y) OVER w AS qy,
                   count() OVER w AS pair
            FROM jpl_horizons_vectors
            -- Not the 17 '(simulation)' entries: hypothetical impactors from planetary-defence
            -- exercises, which Horizons lists among the spacecraft but which never flew.
            WHERE spkid NOT IN (SELECT spkid FROM jpl_horizons_spacecraft WHERE name LIKE '%(simulation)')
            WINDOW w AS (PARTITION BY spkid ORDER BY time ASC ROWS BETWEEN CURRENT ROW AND 1 FOLLOWING)
        )
        ARRAY JOIN range(fill) AS f
        WHERE pair = 2
    )
    WHERE rr < rmax
    UNION ALL
    SELECT x, y, 55, 55, 55 FROM rings
)
SETTINGS output_format_image_width = 1024, output_format_image_height = 1024
FORMAT PNG;
