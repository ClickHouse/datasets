-- The Hertzsprung-Russell diagram of every star within 1,000 parsecs whose distance Gaia knows to
-- better than 10%. Colour (BP - RP, blue to the left) against absolute magnitude (bright at the
-- top), the brightness each star would have at 10 parsecs. The main sequence runs diagonally -
-- stars burning hydrogen, from hot blue giants down to cool red dwarfs; the giant branch climbs off
-- it to the upper right, with the red clump on it; the white dwarfs are the separate sequence at
-- the lower left, and the gap between them and the main sequence is where no star lives for long.
-- Each pixel is tinted with the colour such a star actually has, and lit by how many stars are in it.
--
-- The 1,000 parsec limit keeps the sequences sharp: dust dims and reddens the light of more distant
-- stars, which smears every sequence down and to the right. It is a full scan of the table.
WITH 1024 AS w, 1280 AS h
SELECT x, y,
       toUInt8(255 * v * cr) AS r, toUInt8(255 * v * cg) AS g, toUInt8(255 * v * cb) AS b
FROM
(
    SELECT x, y, least(1., log(n) / (quantileExact(0.999)(log(n)) OVER ())) AS v,
           -- BP-RP -> an approximate star colour: blue-white, white, yellow, orange, red
           0.30 + 0.70 * least(1., greatest(0., (colour + 0.4) / 1.4)) AS cr,
           0.55 + 0.45 * least(1., greatest(0., 1 - abs(colour - 0.9) / 2.2)) AS cg,
           least(1., greatest(0.15, 1 - (colour - 0.3) / 2.0)) AS cb
    FROM
    (
        SELECT toUInt16(floor((c + 0.6) / 4.6 * w)) AS x,
               toUInt16(floor((mg + 4) / 21 * h)) AS y,
               count() AS n, avg(c) AS colour
        FROM
        (
            -- the aliases must not be named after the columns: `assumeNotNull(bp_rp) AS bp_rp`
            -- makes the WHERE below test the alias, which is never null, and every star without
            -- a colour is drawn as a vertical line at BP - RP = 0
            SELECT assumeNotNull(bp_rp) AS c, phot_g_mean_mag + 5 * log10(assumeNotNull(parallax) / 100) AS mg
            FROM dr4_gaia_source
            WHERE parallax_over_error > 10 AND parallax > 1 AND bp_rp IS NOT NULL AND phot_g_mean_mag IS NOT NULL
        )
        WHERE c > -0.6 AND c < 4.0 AND mg > -4 AND mg < 17
        GROUP BY x, y
    )
)
WHERE x < w AND y < h
SETTINGS output_format_image_width = 1024, output_format_image_height = 1280
FORMAT PNG
