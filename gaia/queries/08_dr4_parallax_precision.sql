-- What 66 months of observations buy over DR3's 34: the parallax error of the same star in both
-- releases, by brightness. dr4_dr3_neighbourhood pairs each DR4 source with its DR3 counterpart;
-- the precision of a parallax should improve roughly as the square root of the time spanned and
-- better still where the systematics were the limit.
SELECT
    floor(d4.phot_g_mean_mag) AS g_mag,
    count() AS stars,
    round(median(d3.parallax_error), 4) AS dr3_parallax_error_mas,
    round(median(d4.parallax_error), 4) AS dr4_parallax_error_mas,
    round(median(d3.parallax_error / d4.parallax_error), 2) AS improvement
FROM dr4_dr3_neighbourhood AS n
JOIN dr4_gaia_source AS d4 ON d4.source_id = n.source_id
JOIN gaia_source AS d3 ON d3.source_id = n.dr3_source_id
WHERE n.probable_match AND d3.parallax_error > 0 AND d4.parallax_error > 0
GROUP BY g_mag
ORDER BY g_mag;
