-- Andromeda, the nearest large galaxy, drawn from its individual stars. Gaia is built to measure
-- our own galaxy, but at 2.5 million light years its deepest images still separate the brightest
-- supergiants of M31 one by one, and counting them per pixel draws the galaxy: the bright ring of
-- star formation ten kiloparsecs out, the bulge, and the two companions - M32, the compact blob
-- just below the centre, and NGC 205 further out to the upper right.
--
--     clickhouse client --database datasets --queries-file 11_dr4_andromeda.sql > m31.png
--
-- Only stars fainter than G = 19.5 are counted. The brighter ones are almost all foreground stars
-- of our own galaxy, scattered evenly across the frame; dropping them lets Andromeda stand out.
--
-- The sky is projected gnomonically (onto a plane touching the sphere at the galaxy's centre,
-- north up, east to the left), 4.2 degrees across. The WHERE clause is what keeps this fast: the
-- top bits of source_id are the star's HEALPix pixel, so intDiv(source_id, 2^47) is its level 6
-- pixel (0.84 degrees across) and the list below is the pixels that cover the frame. The primary
-- key turns it into fifteen contiguous runs of the table, a few million rows out of two billion.
WITH 900 AS w, 675 AS h, 10.6847 AS ra0, 41.2690 AS dec0, radians(4.2) / w AS scale,
     intDiv(source_id, 140737488355328) AS h6,
     grid AS
     (
         SELECT toInt32(floor(w / 2 - X / scale)) AS x, toInt32(floor(h / 2 - Y / scale)) AS y, count() AS n
         FROM
         (
             SELECT sin(radians(dec0)) * sin(radians(dec)) + cos(radians(dec0)) * cos(radians(dec)) * cos(radians(ra - ra0)) AS cosc,
                    cos(radians(dec)) * sin(radians(ra - ra0)) / cosc AS X,
                    (cos(radians(dec0)) * sin(radians(dec)) - sin(radians(dec0)) * cos(radians(dec)) * cos(radians(ra - ra0))) / cosc AS Y
             FROM dr4_gaia_source
             WHERE (h6 = 2591 OR h6 = 2605 OR h6 = 2607 OR h6 BETWEEN 2609 AND 2623 OR h6 BETWEEN 2634 AND 2635
                    OR h6 BETWEEN 2656 AND 2671 OR h6 = 2674 OR h6 = 2680 OR h6 = 2682 OR h6 = 2693 OR h6 = 2695
                    OR h6 = 2701 OR h6 BETWEEN 2703 AND 2719 OR h6 BETWEEN 2752 AND 2758 OR h6 BETWEEN 2760 AND 2761)
               AND greatCircleAngle(ra0, dec0, ra, dec) < 3.5
               AND phot_g_mean_mag >= 19.5
         )
         WHERE x >= 0 AND x < w AND y >= 0 AND y < h
         GROUP BY x, y
     ),
     -- the brightest 1% of pixels are clipped, so the crowded centre does not swallow the range
     cells AS (SELECT groupArray((x, y, n)) AS a, quantileExact(0.02)(log(n)) AS lo, quantileExact(0.99)(log(n)) AS hi FROM grid)
SELECT p.1 AS x, p.2 AS y,
       toUInt8(255 * pow(v, 1.6)) AS r, toUInt8(255 * pow(v, 1.1)) AS g, toUInt8(255 * pow(v, 0.75)) AS b
FROM (SELECT arrayJoin(a) AS p, least(1., greatest(0., (log(p.3) - lo) / (hi - lo))) AS v FROM cells)
SETTINGS output_format_image_width = 900, output_format_image_height = 675
FORMAT PNG;
