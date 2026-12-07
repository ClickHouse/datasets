-- The Milky Way from above, drawn with its own Cepheids. Seen from inside, the galaxy is a band
-- across the sky; to see it face-on every star needs a distance, and the stars whose distances hold
-- up across the whole disc are the classical Cepheids, whose pulsation period gives their true
-- brightness (Leavitt's law, calibrated as in query 15).
--
--     clickhouse client --database datasets --queries-file 14_dr4_the_milky_way_from_above.sql > from_above.png
--
-- Seen from the north galactic pole, 44,000 parsecs across, the galactic centre at the middle (the
-- small cross) and the Sun 8,200 pc to the left of it (the small circle); the galaxy turns
-- clockwise in this view. Each gold-to-violet point is a Cepheid: young, massive stars that live
-- in the thin disc where stars are forming, so together they outline the disc out to 20 kpc and
-- beyond, on the far side of the centre too. Their colour is their height above or below the
-- plane: white in the plane, red above, blue below. The outer disc is not flat - it is warped, up
-- on one side and down on the other like the brim of a hat, which is the red and blue at the edges.
-- Behind them, in faint cyan, are the RR Lyrae, old stars of the bulge and the halo: the glow
-- around the centre.
--
-- The near side is far fuller than the far side: dust in the plane hides what lies behind it,
-- even from Gaia, so most Cepheids it can measure are within a few kiloparsecs of the Sun. The
-- line of points running from the Sun through the centre and beyond is the exception - Cepheids
-- seen through the bulge, whose distances are stretched out along the line of sight.
--
-- Why this is not the spiral picture of the Milky Way seen everywhere: nobody has a photograph of
-- our galaxy from outside, and those spirals are artists' impressions - the NASA/JPL-Caltech one
-- by Robert Hurt (2008), ESA's Gaia one (2025), the BeSSeL survey's map. They are drawn to fit
-- real measurements, but mostly not optical ones, because dust in the plane hides the far half of
-- the disc from any optical telescope, Gaia included. The arms across the whole disc come from
-- radio: parallaxes of masers in star-forming clouds, measured by radio telescopes spread across
-- continents to about Gaia's own precision but straight through the dust (some 200 of them, one
-- on the far side of the centre); maps of the 21 cm hydrogen line and of carbon monoxide, which
-- see gas across the whole disc, with distances from its velocity and an assumed rotation; and
-- infrared star counts (Spitzer, 2MASS, WISE), which found the bar. Gaia gives the near part in
-- fine detail - young stars and 3D dust within a few kiloparsecs of the Sun - and the rest of the
-- spiral is filled in by analogy with other galaxies. A map made from measurements alone looks
-- like this one: full around the Sun, sparse beyond, shaped by where we can see.
WITH 4096 AS ns, 8200 AS r0,
     stars AS
     (
         SELECT 1 AS kind, source_id,
                -- the distance modulus from the period and the Wesenheit magnitude
                pow(10, (int_average_g - 1.90 * assumeNotNull(int_average_bp - int_average_rp) + 3.317 * log10(assumeNotNull(pf)) + 2.475) / 5 + 1) AS d
         FROM dr4_vari_cepheid
         WHERE type_best_classification = 'DCEP' AND mode_best_classification = 'FUNDAMENTAL'
           AND pf IS NOT NULL AND int_average_bp IS NOT NULL AND int_average_rp IS NOT NULL
         UNION ALL
         SELECT 2 AS kind, source_id,
                -- RR Lyrae: dereddened G against M_G = 0.32 [Fe/H] + 1.11, at [Fe/H] = -1.5 when unknown
                pow(10, (int_average_g - ifNull(g_absorption, 0) - (0.32 * ifNull(metallicity, -1.5) + 1.11)) / 5 + 1) AS d
         FROM dr4_vari_rrlyrae
     ),
     positions AS
     (
         -- HEALPix nested pix2ang at nside = 4096 (level 12): face, then x and y within the face
         SELECT kind, d, cell, 90 - degrees(acos(zz)) AS dec, degrees((jp - (kshift + 1) * 0.5) * (pi() / 2 / nr)) AS ra
         FROM
         (
             SELECT kind, d, cell, jr, nr, kshift,
                 multiIf(jr < ns, 1 - nr * nr / (3 * ns * ns), jr > 3 * ns, nr * nr / (3 * ns * ns) - 1, (2 * ns - jr) * 2 / (3 * ns)) AS zz,
                 ([1, 3, 5, 7, 0, 2, 4, 6, 1, 3, 5, 7][face + 1] * nr + x - y + 1 + kshift) / 2 AS jp0,
                 multiIf(jp0 > 4 * ns, jp0 - 4 * ns, jp0 < 1, jp0 + 4 * ns, jp0) AS jp
             FROM
             (
                 SELECT kind, d, cell, face, x, y,
                     toInt64([2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4][face + 1]) * ns - x - y - 1 AS jr,
                     multiIf(jr < ns, jr, jr > 3 * ns, 4 * ns - jr, ns) AS nr,
                     if(jr >= ns AND jr <= 3 * ns, bitAnd(jr - ns, 1), 0) AS kshift
                 FROM
                 (
                     SELECT kind, d, cell, toInt64(bitShiftRight(hp, 24)) AS face,
                         toInt64(arraySum(i -> bitShiftLeft(bitAnd(bitShiftRight(hp, 2 * i), 1), i), range(12))) AS x,
                         toInt64(arraySum(i -> bitShiftLeft(bitAnd(bitShiftRight(hp, 2 * i + 1), 1), i), range(12))) AS y
                     -- the level 12 pixel for the position, and the level 5 pixel (1.8 degrees) for grouping
                     FROM (SELECT kind, d, intDiv(source_id, 34359738368) AS hp, intDiv(source_id, 562949953421312) AS cell FROM stars)
                 )
             )
         )
     ),
     galactic AS
     (
         -- equatorial to galactic: the north galactic pole is at RA 192.85948, Dec 27.12825
         SELECT kind, d, cell,
             asin(sin(radians(dec)) * sin(radians(27.12825)) + cos(radians(dec)) * cos(radians(27.12825)) * cos(radians(ra - 192.85948))) AS rb,
             radians(122.93192) - atan2(cos(radians(dec)) * sin(radians(ra - 192.85948)),
                                        sin(radians(dec)) * cos(radians(27.12825)) - cos(radians(dec)) * sin(radians(27.12825)) * cos(radians(ra - 192.85948))) AS rl
         FROM positions
     ),
     placed AS
     (
         -- x towards the galactic centre (to the right), y towards l = 90 degrees (up), z to the north
         -- galactic pole; the Sun is 8,200 parsecs from the centre. Only stars of our own galaxy.
         SELECT kind, d * cos(rb) * cos(rl) - r0 AS gx, d * cos(rb) * sin(rl) AS gy, d * sin(rb) AS gz
         FROM galactic
         WHERE d < 30000
     ),
     grid AS
     (
         -- 55 pc a pixel; Cepheids are drawn 3 x 3 so that single stars show
         SELECT x, y, countIf(kind = 2) AS rrlyrae, countIf(kind = 1) AS cepheids, avg(if(kind = 1, gz, NULL)) AS z
         FROM
         (
             SELECT kind, gz, toInt32(floor(400 + gx / 55)) + o.1 AS x, toInt32(floor(400 - gy / 55)) + o.2 AS y
             FROM placed
             ARRAY JOIN if(kind = 1, [(-1, -1), (0, -1), (1, -1), (-1, 0), (0, 0), (1, 0), (-1, 1), (0, 1), (1, 1)], [(0, 0)]) AS o
         )
         WHERE x BETWEEN 0 AND 799 AND y BETWEEN 0 AND 799
         GROUP BY x, y
     )
SELECT toUInt16(x) AS x, toUInt16(y) AS y,
       toUInt8(least(255, 255 * (sum(cr) + sum(rv) * 0.15 + sum(mv)))) AS r,
       toUInt8(least(255, 255 * (sum(cg) + sum(rv) * 0.55 + sum(mv)))) AS g,
       toUInt8(least(255, 255 * (sum(cb) + sum(rv) * 0.65 + sum(mv)))) AS b
FROM
(
    -- a Cepheid's colour from its height: white in the plane, red at +1 kpc and above, blue at -1 kpc
    SELECT x, y,
           if(cepheids = 0, 0, 1.0) AS cr0, greatest(-1, least(1, ifNull(z, 0) / 1000)) AS t,
           if(cepheids = 0, 0, if(t > 0, 1.0, 1.0 + 0.6 * t)) AS cr,
           if(cepheids = 0, 0, 0.95 - 0.55 * abs(t)) AS cg,
           if(cepheids = 0, 0, if(t < 0, 1.0, 1.0 - 0.6 * t)) AS cb,
           if(rrlyrae = 0, 0, 0.10 + 0.55 * least(1, log(rrlyrae) / log(300))) AS rv, 0 AS mv
    FROM grid
    UNION ALL
    -- the galactic centre, a small cross, and the Sun, a small ring
    SELECT toInt32(400 + c.1), toInt32(400 + c.2), 0, 0, 0, 0, 0, 0, 0.9
    FROM (SELECT arrayJoin(arrayFlatten(arrayMap(i -> [(i, 0), (0, i)], [-9, -8, -7, -6, -5, -4, 4, 5, 6, 7, 8, 9]))) AS c)
    UNION ALL
    SELECT toInt32(400 - 149 + round(r * cos(a))), toInt32(400 + round(r * sin(a))), 0, 0, 0, 0, 0, 0, 0.9
    FROM (SELECT number * pi() / 32 AS a, arrayJoin([8, 9]) AS r FROM numbers(64))
)
GROUP BY x, y
SETTINGS output_format_image_width = 800, output_format_image_height = 800
FORMAT PNG;
