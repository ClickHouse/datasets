-- The Large and Small Magellanic Clouds, the two dwarf galaxies orbiting the Milky Way, drawn from
-- forty million of their stars. Both are close enough - 160,000 and 200,000 light years - that
-- Gaia resolves them into stars by the million. The Large Cloud on the left shows its off-centre
-- bar and the ragged ring of star formation around it; the Small Cloud on the right trails the
-- Magellanic Bridge towards it, a stream of young stars pulled out when the two last passed close
-- to each other a few hundred million years ago. The bright knot to the right of the Small Cloud
-- is 47 Tucanae and the smaller one above it NGC 362: globular clusters of our own galaxy that
-- happen to lie in front of it, thirty times closer.
--
--     clickhouse client --database datasets --queries-file 13_dr4_magellanic_clouds.sql > clouds.png
--
-- Each pixel is coloured by the light Gaia measured in its three passbands - the red RP flux as
-- red, the broad G band as green, the blue BP flux as blue - summed over the stars in it and put
-- through one common asinh stretch, so the colours are the stars' own: the old population of the
-- bar is a warm white, the star-forming regions around it blue.
--
-- The sky is projected gnomonically onto a plane touching it between the two galaxies, north up
-- and east to the left. The frame is too big for a cone search to be cheap, so the WHERE clause
-- names the 48 HEALPix level 3 pixels (7.3 degrees across) that cover it: intDiv(source_id, 2^53)
-- is a star's level 3 pixel, and the primary key reads just those stretches of the table.
WITH 1600 AS w, 1100 AS h, 50.0 AS ra0, -73.5 AS dec0, radians(38.) / w AS scale,
     grid AS
     (
         SELECT toInt32(floor(w / 2 - X / scale)) AS x, toInt32(floor(h / 2 - Y / scale)) AS y,
                sum(ifNull(phot_rp_mean_flux, 0)) * 0.8 AS fr, sum(ifNull(phot_g_mean_flux, 0)) * 0.55 AS fg,
                sum(ifNull(phot_bp_mean_flux, 0)) * 1.25 AS fb
         FROM
         (
             SELECT phot_rp_mean_flux, phot_g_mean_flux, phot_bp_mean_flux,
                    sin(radians(dec0)) * sin(radians(dec)) + cos(radians(dec0)) * cos(radians(dec)) * cos(radians(ra - ra0)) AS cosc,
                    cos(radians(dec)) * sin(radians(ra - ra0)) / cosc AS X,
                    (cos(radians(dec0)) * sin(radians(dec)) - sin(radians(dec0)) * cos(radians(dec)) * cos(radians(ra - ra0))) / cosc AS Y
             FROM dr4_gaia_source
             WHERE intDiv(source_id, 9007199254740992) IN (512, 513, 514, 515, 516, 517, 518, 519, 520, 521, 522, 523,
                       524, 525, 526, 527, 528, 529, 530, 531, 536, 544, 545, 546, 547, 548, 576, 577, 578, 579, 584,
                       585, 586, 587, 608, 610, 640, 641, 642, 704, 705, 706, 707, 708, 709, 710, 720, 721)
               AND greatCircleAngle(ra0, dec0, ra, dec) < 25
         )
         WHERE cosc > 0 AND x >= 0 AND x < w AND y >= 0 AND y < h
         GROUP BY x, y
     ),
     -- the stretch: s, the soft knee, sits near the typical pixel's brightness, and m, the white
     -- point, clips the brightest 0.2% of pixels (bright foreground stars) rather than scaling to them
     cells AS (SELECT groupArray((x, y, fr, fg, fb)) AS a, quantileExact(0.998)(fg) AS m, quantileExact(0.5)(fg) * 0.8 AS s FROM grid)
SELECT p.1 AS x, p.2 AS y,
       toUInt8(255 * least(1., asinh(p.3 / s) / asinh(m / s))) AS r,
       toUInt8(255 * least(1., asinh(p.4 / s) / asinh(m / s))) AS g,
       toUInt8(255 * least(1., asinh(p.5 / s) / asinh(m / s))) AS b
FROM (SELECT arrayJoin(a) AS p, m, s FROM cells)
SETTINGS output_format_image_width = 1600, output_format_image_height = 1100
FORMAT PNG;
