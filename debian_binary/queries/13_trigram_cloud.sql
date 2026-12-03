-- The trigrams of libc as points in a turning cube. A 3-D picture of a file's byte statistics,
-- rendered as an animated PNG by one query.
--     clickhouse client --database datasets --queries-file 13_trigram_cloud.sql > libc-trigrams.png
--
-- The idea is ..cantor.dust..'s and Veles': take each overlapping trigram (byte i, byte i+1,
-- byte i+2) - the same trigrams queries 10 and 11 paint as colours - as a point (x, y, z) in the
-- 256-cube, and look at the cloud. Each point here is also coloured by its own trigram, so the
-- black corner is (0, 0, 0) and the white one (255, 255, 255), and the cube's red, green and blue
-- edges are its three axes.
--
-- What the shape says: ASCII text is a dense small cube near the middle of the space (all three
-- bytes in 0x20-0x7E); zero padding and small integers pile up along the edges and faces that
-- meet at the black corner; and machine code is a spread-out cloud with planes through it where
-- one position is a common opcode or prefix. Compressed or encrypted data would fill the cube
-- uniformly - try a .jpg or a .gz in place of libc.
--
-- libc has 310,690 distinct trigrams, enough to fill the cube's faces solid so that the nearest
-- face hides everything behind it; the 46,116 that occur at least five times keep the structure
-- and let you see into it.
--
-- The rendering is ordinary SQL: rotate every point for each of 36 frames, project
-- orthographically, and keep the nearest point per pixel with argMax over depth - a z-buffer as
-- a GROUP BY. `t` makes FORMAT PNG write one frame per value, in units of 1/60 s, so a step of 5
-- is twelve frames a second and the full turn takes three.
WITH 36 AS frames, 0.42 AS tilt, 1.06 AS scale
SELECT x, y, f * 5 AS t,
       toUInt8(c.1 * shade) AS r, toUInt8(c.2 * shade) AS g, toUInt8(c.3 * shade) AS b
FROM
(
    -- nearer is brighter: a little depth cueing, or the far side of the cloud reads as the front
    SELECT f, x, y, argMax(colour, depth) AS c, 0.35 + 0.65 * (max(depth) + 222) / 444 AS shade
    FROM
    (
        SELECT
            f,
            2 * pi() * f / frames AS angle,
            px - 127.5 AS cx, py - 127.5 AS cy, pz - 127.5 AS cz,
            cx * cos(angle) + cz * sin(angle) AS rx,
            -cx * sin(angle) + cz * cos(angle) AS rz,
            cy * cos(tilt) - rz * sin(tilt) AS ry,
            cy * sin(tilt) + rz * cos(tilt) AS depth,
            toUInt16(256 + rx * scale) AS x,
            toUInt16(256 - ry * scale) AS y,
            colour
        FROM
        (
            -- the points: each trigram that occurs at least five times, once
            SELECT c0 AS px, c1 AS py, c2 AS pz, (c0, c1, c2) AS colour
            FROM
            (
                SELECT arraySlice(bytes, 1, length(bytes) - 2) AS t0,
                       arraySlice(bytes, 2, length(bytes) - 2) AS t1,
                       arraySlice(bytes, 3, length(bytes) - 2) AS t2
                FROM
                (
                    SELECT reinterpret(content, 'Array(UInt8)') AS bytes
                    FROM debian_binary_files
                    WHERE package = 'libc6' AND member = 'data'
                      AND path = '/usr/lib/x86_64-linux-gnu/libc.so.6'
                    LIMIT 1
                )
            )
            ARRAY JOIN t0 AS c0, t1 AS c1, t2 AS c2
            GROUP BY c0, c1, c2
            HAVING count() >= 5

            UNION ALL

            -- the twelve edges of the cube, in grey, so the rotation can be followed
            SELECT e[1], e[2], e[3], (90, 90, 90)
            FROM numbers(256)
            ARRAY JOIN [[number, 0, 0], [number, 255, 0], [number, 0, 255], [number, 255, 255],
                        [0, number, 0], [255, number, 0], [0, number, 255], [255, number, 255],
                        [0, 0, number], [255, 0, number], [0, 255, number], [255, 255, number]] AS e
        )
        ARRAY JOIN range(frames) AS f
    )
    GROUP BY f, x, y
)
SETTINGS output_format_image_width = 512, output_format_image_height = 512
FORMAT PNG;
