-- The Local Group from above: our galaxy, Andromeda, Triangulum and their satellites. They are
-- placed in three dimensions by Gaia's own standard candles: its parallaxes give out a few
-- kiloparsecs from the Sun, and past that the distances come from pulsating stars whose true
-- brightness is known.
--
--     clickhouse client --database datasets --queries-file 15_dr4_the_local_group.sql > local_group.png
--
-- Two panels, both seen from the north galactic pole, with the direction from the Sun to the
-- galactic centre to the right. Left, 1.6 million parsecs across: the Milky Way and its halo, the
-- bright blob low in the middle; Andromeda (M31) to the upper left, 0.8 Mpc away, with Triangulum
-- (M33) beside it; and Barnard's Galaxy (NGC 6822), the lone white point at 0.5 Mpc to the right.
-- Right, 600,000 parsecs across and centred on the galactic centre: the halo of old stars, and in
-- white the galaxies orbiting ours - the Large and Small Magellanic Clouds just below the centre,
-- and further out, one knot each, the dwarf spheroidals Sculptor, Draco, Ursa Minor, Sextans,
-- Carina and Crater II, 70 to 120 kpc away. One of the knots is not a galaxy: NGC 2419, a globular
-- cluster so far out (90 kpc) that it passes for one. The cyan streak through the centre to the
-- right is the bulge, smeared along the line of sight by dust.
--
-- Gold points are classical Cepheids: young supergiants whose pulsation period gives their
-- luminosity (Leavitt's law). Their distance uses the Wesenheit magnitude G - 1.90 (BP - RP), which
-- cancels dust, with a slope of -3.317 per decade of period, and one constant fixed so that the
-- Large Magellanic Cloud lands at its eclipsing-binary distance modulus of 18.477. With that single
-- anchor, Gaia's Cepheids put the Small Cloud at 66 kpc (62 in the literature), NGC 6822 at 506
-- (500), Andromeda at 800 (765) and Triangulum at 970 (860). Cyan points are RR Lyrae: old, faint
-- pulsators all of about the same brightness, M_G = 0.32 [Fe/H] + 1.11, which reach about 100 kpc
-- and trace the halo. White points are the stars of other galaxies (see the grouped step below).
--
-- The variable star tables carry no coordinates. They do not need to: the top bits of source_id
-- are the star's HEALPix level 12 pixel, 0.014 degrees across, and decoding it (pix2ang, as in
-- query 10) gives a position far finer than this map can show.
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
     grouped AS
     (
         -- One star's distance from Leavitt's law is good to 10 or 20 percent, which at Andromeda is
         -- 150 kpc: drawn star by star, every distant galaxy becomes a long streak pointing at the
         -- Sun. Galaxies are measured the way astronomers do it, by the median over their members:
         -- where a 1.8 degree patch of sky holds 25 or more RR Lyrae beyond 30 kpc, or 3 Cepheids (no
         -- Cepheid of our own galaxy is that far out), that patch is another galaxy, and its stars are
         -- all placed at their median distance and drawn as kind 3. Only away from the Milky Way's
         -- plane, more than 15 degrees: towards the bulge, RR Lyrae dimmed by dust nobody corrected
         -- for look far too distant, and there are enough of them to pass for a galaxy. Every star
         -- not in such a patch - the Milky Way and the scattered stars of its halo - keeps its own.
         SELECT if(galaxy, 3, kind) AS kind, if(galaxy, m, d) AS d, rb, rl
         FROM
         (
             SELECT kind, d, rb, rl, median(d) OVER w AS m,
                    d > 30000 AND abs(rb) > radians(15) AND count() OVER w >= if(kind = 1, 3, 25) AS galaxy
             FROM galactic
             WINDOW w AS (PARTITION BY kind, cell, d > 30000)
         )
     ),
     galactocentric AS
     (
         -- x towards the galactic centre, y towards l = 90 degrees, the direction the Sun is moving;
         -- the Sun is 8,200 parsecs from the centre
         SELECT kind, d * cos(rb) * cos(rl) - r0 AS gx, d * cos(rb) * sin(rl) AS gy
         FROM grouped
     ),
     -- two panels of 800 x 800: the whole Local Group, centred between the Milky Way and Andromeda,
     -- and the Milky Way's own neighbourhood; x grows to the right, y up
     grid AS
     (
         SELECT x, y, countIf(kind = 1) AS cepheids, countIf(kind = 2) AS rrlyrae, countIf(kind = 3) AS galaxies
         FROM
         (
             -- at 2 kpc a pixel a whole galaxy is a few pixels, so here each star is drawn 3 x 3
             SELECT kind, toInt32(floor(400 + (gx + 250000) / 2000)) + o.1 AS x, toInt32(floor(400 - (gy - 350000) / 2000)) + o.2 AS y
             FROM galactocentric ARRAY JOIN [(-1, -1), (0, -1), (1, -1), (-1, 0), (0, 0), (1, 0), (-1, 1), (0, 1), (1, 1)] AS o
             UNION ALL
             -- here only the other galaxies' stars are drawn 3 x 3, so the small satellites show
             SELECT kind, toInt32(floor(1200 + gx / 750)) + o.1 AS x, toInt32(floor(400 - gy / 750)) + o.2 AS y
             FROM galactocentric
             ARRAY JOIN if(kind = 3, [(-1, -1), (0, -1), (1, -1), (-1, 0), (0, 0), (1, 0), (-1, 1), (0, 1), (1, 1)], [(0, 0)]) AS o
         )
         WHERE (x BETWEEN 0 AND 797 OR x BETWEEN 802 AND 1599) AND y BETWEEN 0 AND 799
         GROUP BY x, y
     )
SELECT toUInt16(x) AS x, toUInt16(y) AS y,
       -- each pixel lit by how many stars are in it, a single star already clearly visible
       toUInt8(least(255, 255 * (cv * 1.00 + rv * 0.25 + gv))) AS r,
       toUInt8(least(255, 255 * (cv * 0.80 + rv * 0.85 + gv))) AS g,
       toUInt8(least(255, 255 * (cv * 0.25 + rv * 1.00 + gv))) AS b
FROM
(
    SELECT x, y, if(cepheids = 0, 0, 0.45 + 0.55 * least(1, log(cepheids) / log(40))) AS cv,
                 if(rrlyrae = 0, 0, 0.35 + 0.65 * least(1, log(rrlyrae) / log(400))) AS rv,
                 if(galaxies = 0, 0, 0.55 + 0.45 * least(1, log(galaxies) / log(100))) AS gv
    FROM grid
    -- a dim line between the panels
    UNION ALL SELECT toInt32(799 + number % 2) AS x, toInt32(intDiv(number, 2)) AS y, 0.12, 0.12, 0 FROM numbers(1600)
)
SETTINGS output_format_image_width = 1600, output_format_image_height = 800
FORMAT PNG;
