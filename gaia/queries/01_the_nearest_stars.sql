-- The closest stars to the Sun. Parallax is the apparent shift of a star against the background as
-- the Earth moves around its orbit, in milliarcseconds; distance in parsecs is simply 1000/parallax.
-- Only sources whose parallax is measured far better than its own error are trustworthy this way.
SELECT
    source_id,
    round(1000 / parallax, 3) AS distance_pc,
    round(1000 / parallax * 3.26156, 3) AS distance_ly,
    round(parallax, 3) AS parallax_mas,
    round(parallax_over_error, 1) AS significance,
    round(phot_g_mean_mag, 2) AS g_mag,
    round(pm, 1) AS proper_motion_mas_yr
FROM gaia_source
WHERE parallax IS NOT NULL AND parallax > 0 AND parallax_over_error > 20
ORDER BY parallax DESC
LIMIT 1000;
