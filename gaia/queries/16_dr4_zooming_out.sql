-- Zooming out: a million galaxies and three million quasars. The quarter of them that lie in a
-- slice of the universe 30 degrees thick around the celestial equator are drawn at the distance
-- their redshift gives, seen from above. The previous picture, the whole Local Group, would be a single pixel at the centre of
-- the left one.
--
--     clickhouse client --database datasets --queries-file 16_dr4_zooming_out.sql > universe.png
--
-- Left, 2.6 billion parsecs across: galaxies, gold, out to redshift 0.3. Gaia sees the brightest,
-- nearest ones, so they thin out with distance; the two empty wedges are the zone of avoidance,
-- where the Milky Way's own disc crosses the slice and its dust and stars hide everything behind.
-- Right, the same slice out to 8.5 billion parsecs in every direction: the galaxies are the small
-- gold core, inside the square that marks the left panel, and around them are the quasars, blue -
-- galaxies whose central black holes are swallowing matter so fast that they outshine everything
-- else and are visible across most of the observable universe. The farthest are at redshift 6,
-- seen as they were less than a billion years after the Big Bang. The rings in the quasars are not
-- shells in the universe: they are redshifts Gaia's low-resolution spectra prefer, where a quasar's
-- strong emission lines cross from one part of the spectrum to another and the fit locks on.
--
-- A redshift is turned into a distance by integrating the expansion history of the universe:
-- the comoving distance is c / H0 times the integral of dz / sqrt(0.31 (1 + z)^3 + 0.69) from 0 to z,
-- for a flat universe with 31% matter and H0 = 67.7 km/s/Mpc (Planck 2018). The integral is a sum
-- over 100 steps in arraySum. Gaia's redshifts come from its low-resolution BP/RP spectra, so they
-- are rough - good to a few percent for quasars, and much worse for galaxies, which is why there
-- are no visible filaments and walls: the cosmic web is smeared out along each line of sight.
--
-- The candidate tables carry no coordinates; as in queries 10 and 15 the position is decoded from
-- the HEALPix pixel in the top bits of source_id. Only the purer half of each list is used: the
-- objects that Gaia's own classifier (DSC) also calls a quasar, or a galaxy.
WITH 4096 AS ns,
     objects AS
     (
         SELECT 1 AS kind, source_id, assumeNotNull(redshift_ugc) AS z FROM dr4_galaxy_candidates
         WHERE classlabel_dsc = 'galaxy' AND redshift_ugc IS NOT NULL
         UNION ALL
         SELECT 2 AS kind, source_id, assumeNotNull(redshift_qsoc) AS z FROM dr4_qso_candidates
         WHERE classlabel_dsc = 'quasar' AND redshift_qsoc IS NOT NULL
     ),
     positions AS
     (
         -- HEALPix nested pix2ang at nside = 4096 (level 12): face, then x and y within the face
         SELECT kind, z, 90 - degrees(acos(zz)) AS dec, degrees((jp - (kshift + 1) * 0.5) * (pi() / 2 / nr)) AS ra
         FROM
         (
             SELECT kind, z, jr, nr, kshift,
                 multiIf(jr < ns, 1 - nr * nr / (3 * ns * ns), jr > 3 * ns, nr * nr / (3 * ns * ns) - 1, (2 * ns - jr) * 2 / (3 * ns)) AS zz,
                 ([1, 3, 5, 7, 0, 2, 4, 6, 1, 3, 5, 7][face + 1] * nr + x - y + 1 + kshift) / 2 AS jp0,
                 multiIf(jp0 > 4 * ns, jp0 - 4 * ns, jp0 < 1, jp0 + 4 * ns, jp0) AS jp
             FROM
             (
                 SELECT kind, z, face, x, y,
                     toInt64([2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4][face + 1]) * ns - x - y - 1 AS jr,
                     multiIf(jr < ns, jr, jr > 3 * ns, 4 * ns - jr, ns) AS nr,
                     if(jr >= ns AND jr <= 3 * ns, bitAnd(jr - ns, 1), 0) AS kshift
                 FROM
                 (
                     SELECT kind, z, toInt64(bitShiftRight(hp, 24)) AS face,
                         toInt64(arraySum(i -> bitShiftLeft(bitAnd(bitShiftRight(hp, 2 * i), 1), i), range(12))) AS x,
                         toInt64(arraySum(i -> bitShiftLeft(bitAnd(bitShiftRight(hp, 2 * i + 1), 1), i), range(12))) AS y
                     FROM (SELECT kind, z, intDiv(source_id, 34359738368) AS hp FROM objects)
                 )
             )
         )
     ),
     placed AS
     (
         -- comoving distance in megaparsecs, then the position in the equatorial plane: x towards
         -- right ascension 0, y towards 90 degrees, the slice is the 30 degrees around the equator
         SELECT kind, dc * cos(radians(dec)) * cos(radians(ra)) AS px, dc * cos(radians(dec)) * sin(radians(ra)) AS py
         FROM
         (
             SELECT kind, ra, dec,
                    299792.458 / 67.7 * z / 100 * arraySum(i -> 1 / sqrt(0.31 * pow(1 + (i + 0.5) * z / 100, 3) + 0.69), range(100)) AS dc
             FROM positions
             WHERE abs(dec) < 15
         )
     ),
     grid AS
     (
         -- two panels of 800 x 800: 3.25 Mpc a pixel on the left, 21.25 on the right
         SELECT x, y, countIf(kind = 1) AS galaxies, countIf(kind = 2) AS quasars
         FROM
         (
             SELECT kind, toInt32(floor(400 + px / 3.25)) AS x, toInt32(floor(400 - py / 3.25)) AS y FROM placed
             UNION ALL
             SELECT kind, toInt32(floor(1200 + px / 21.25)) AS x, toInt32(floor(400 - py / 21.25)) AS y FROM placed
         )
         WHERE (x BETWEEN 0 AND 797 OR x BETWEEN 802 AND 1599) AND y BETWEEN 0 AND 799
         GROUP BY x, y
     )
SELECT toUInt16(x) AS x, toUInt16(y) AS y,
       toUInt8(least(255, 255 * (sum(gv) * 1.00 + sum(qv) * 0.30 + sum(lv)))) AS r,
       toUInt8(least(255, 255 * (sum(gv) * 0.78 + sum(qv) * 0.55 + sum(lv)))) AS g,
       toUInt8(least(255, 255 * (sum(gv) * 0.30 + sum(qv) * 1.00 + sum(lv)))) AS b
FROM
(
    SELECT x, y, if(galaxies = 0, 0, 0.25 + 0.75 * least(1, log(galaxies) / log(60))) AS gv,
                 if(quasars = 0, 0, 0.25 + 0.75 * least(1, log(quasars) / log(25))) AS qv, 0 AS lv
    FROM grid
    UNION ALL
    -- a dim line between the panels, and on the right a square marking the left panel's extent
    SELECT toInt32(799 + number % 2), toInt32(intDiv(number, 2)), 0, 0, 0.15 FROM numbers(1600)
    UNION ALL
    SELECT toInt32(1200 + e.1), toInt32(400 + e.2), 0, 0, 0.8
    FROM (SELECT arrayJoin(arrayConcat(arrayMap(i -> (i - 61, -61), range(123)), arrayMap(i -> (i - 61, 61), range(123)),
                                       arrayMap(i -> (-61, i - 61), range(123)), arrayMap(i -> (61, i - 61), range(123)))) AS e)
)
GROUP BY x, y
SETTINGS output_format_image_width = 1600, output_format_image_height = 800
FORMAT PNG;
