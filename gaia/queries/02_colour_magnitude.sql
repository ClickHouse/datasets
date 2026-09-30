-- The Hertzsprung-Russell diagram, drawn from raw counts: colour across, brightness down. Almost
-- every star sits on the main sequence running from hot and bright to cool and faint; the clump
-- above it to the right is red giants. This one plot reorganised astronomy in 1910 and Gaia made
-- the sharpest version of it ever drawn.
SELECT
    round(bp_rp, 1) AS colour_bp_rp,
    round(phot_g_mean_mag + 5 * log10(parallax / 1000) + 5, 0) AS absolute_g,
    count() AS stars
FROM gaia_source
WHERE parallax IS NOT NULL AND parallax_over_error > 10 AND bp_rp IS NOT NULL
  AND phot_g_mean_mag IS NOT NULL
GROUP BY colour_bp_rp, absolute_g
HAVING stars > 20
ORDER BY colour_bp_rp, absolute_g;
