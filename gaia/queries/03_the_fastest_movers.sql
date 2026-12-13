-- The stars crossing the sky fastest. Proper motion is angular, so the leaders are mostly nearby
-- and faint rather than intrinsically fast - Barnard's Star moves a quarter of a degree per century
-- because it is six light years away, not because it is quick.
SELECT
    source_id,
    round(pm, 1) AS proper_motion_mas_yr,
    round(1000 / parallax, 2) AS distance_pc,
    round(phot_g_mean_mag, 2) AS g_mag,
    round(radial_velocity, 1) AS radial_velocity_km_s,
    round(ra, 4) AS ra, round(dec, 4) AS dec
FROM gaia_source
WHERE pm IS NOT NULL AND parallax IS NOT NULL AND parallax_over_error > 10
ORDER BY pm DESC LIMIT 1000;
