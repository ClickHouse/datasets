-- The whole sky as Gaia sees it: two billion stars, drawn by the server as a PNG. The map is in
-- galactic coordinates, the plane of the Milky Way across the middle and its centre at the centre.
--
--     clickhouse client --database datasets --queries-file 10_dr4_the_whole_sky.sql > sky.png
--
-- Nothing here is a photograph - every pixel is a count of catalogue entries. The dark lanes along
-- the plane are dust clouds hiding the stars behind them; the two smudges below the plane at the
-- lower right are the Large and Small Magellanic Clouds, galaxies orbiting ours; the small one
-- below the plane on the left is Andromeda, 2.5 million light years away, its brightest stars
-- resolved one by one, with its smaller neighbour M33 just below it. The bright glow above and
-- below the centre is the bulge, seen through the gaps in the dust.
--
-- The query reads only source_id. Its top bits are the HEALPix pixel the star lies in (level 12,
-- nested), so dividing by 2^41 gives the level 9 pixel - 3.1 million cells of 0.013 square
-- degrees - and counting per pixel needs no coordinates at all. The cell centres are worked out
-- from the pixel numbers afterwards (HEALPix's pix2ang: de-interleave the bits into x and y within
-- one of the twelve base faces, then ring and position within the ring), turned from equatorial to
-- galactic coordinates, and laid out with the Hammer projection, which keeps areas equal so the
-- density is honest everywhere. Longitude grows to the left, as on the sky seen from inside.
WITH 2048 AS w, 1024 AS h,
     counts AS
     (
         SELECT intDiv(source_id, 2199023255552) AS hp, count() AS c
         FROM dr4_gaia_source
         GROUP BY hp
     ),
     centres AS
     (
         -- HEALPix nested pix2ang at nside = 512: face, then x and y within the face
         SELECT c, cdec, cra
         FROM
         (
             SELECT c, 90 - degrees(acos(zz)) AS cdec, degrees((jp - (kshift + 1) * 0.5) * (pi() / 2 / nr)) AS cra
             FROM
             (
                 SELECT c, jr, nr, kshift,
                     multiIf(jr < 512, 1 - nr * nr / 786432, jr > 1536, nr * nr / 786432 - 1, (1024 - jr) * 2 / 1536) AS zz,
                     ([1, 3, 5, 7, 0, 2, 4, 6, 1, 3, 5, 7][face + 1] * nr + x - y + 1 + kshift) / 2 AS jp0,
                     multiIf(jp0 > 2048, jp0 - 2048, jp0 < 1, jp0 + 2048, jp0) AS jp
                 FROM
                 (
                     SELECT c, face, x, y,
                         toInt64([2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4][face + 1]) * 512 - x - y - 1 AS jr,
                         multiIf(jr < 512, jr, jr > 1536, 2048 - jr, 512) AS nr,
                         if(jr >= 512 AND jr <= 1536, bitAnd(jr - 512, 1), 0) AS kshift
                     FROM
                     (
                         SELECT c, toInt64(bitShiftRight(hp, 18)) AS face,
                             toInt64(arraySum(i -> bitShiftLeft(bitAnd(bitShiftRight(hp, 2 * i), 1), i), range(9))) AS x,
                             toInt64(arraySum(i -> bitShiftLeft(bitAnd(bitShiftRight(hp, 2 * i + 1), 1), i), range(9))) AS y
                         FROM counts
                     )
                 )
             )
         )
     ),
     galactic AS
     (
         -- equatorial to galactic: the north galactic pole is at RA 192.85948, Dec 27.12825
         SELECT c,
             asin(sin(radians(cdec)) * sin(radians(27.12825)) + cos(radians(cdec)) * cos(radians(27.12825)) * cos(radians(cra - 192.85948))) AS rb,
             radians(122.93192) - atan2(cos(radians(cdec)) * sin(radians(cra - 192.85948)),
                                        sin(radians(cdec)) * cos(radians(27.12825)) - cos(radians(cdec)) * sin(radians(27.12825)) * cos(radians(cra - 192.85948))) AS rl0,
             -- longitude into (-pi, pi], so the galactic centre is in the middle of the picture
             rl0 - 2 * pi() * round(rl0 / (2 * pi())) AS rl
         FROM centres
     ),
     grid AS
     (
         -- Hammer projection; several cells land in one pixel near the middle and the average is
         -- taken, not the sum, so the cell grid does not print a moire pattern on the image
         SELECT toUInt16(least(w - 1, floor((1 - cos(rb) * sin(rl / 2) / zh) / 2 * w))) AS x,
                toUInt16(least(h - 1, floor((1 - sin(rb) / zh) / 2 * h))) AS y,
                avg(c) AS n
         FROM (SELECT *, sqrt(1 + cos(rb) * cos(rl / 2)) AS zh FROM galactic)
         GROUP BY x, y
     ),
     -- collected once: a WITH subquery is inlined, and reading it twice would count the stars twice
     cells AS (SELECT groupArray((x, y, n)) AS a, quantileExact(0.002)(log(n)) AS lo, quantileExact(0.9995)(log(n)) AS hi FROM grid)
SELECT p.1 AS x, p.2 AS y,
       toUInt8(255 * pow(v, 1.7)) AS r, toUInt8(255 * pow(v, 1.15)) AS g, toUInt8(255 * pow(v, 0.75)) AS b
FROM (SELECT arrayJoin(a) AS p, least(1., greatest(0., (log(p.3) - lo) / (hi - lo))) AS v FROM cells)
SETTINGS output_format_image_width = 2048, output_format_image_height = 1024
FORMAT PNG;
