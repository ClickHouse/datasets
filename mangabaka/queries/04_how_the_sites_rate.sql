-- How the upstream sites rate the same series. Each site's normalised rating (0-100) against
-- MangaBaka's combined one, over the series both have.
--
-- sources holds one tuple per site that has the series; these ratings are each site's own data,
-- under that site's terms.
SELECT
    s.site,
    count() AS series_rated,
    round(avg(s.rating_normalized), 1) AS avg_site_rating,
    round(avg(rating), 1) AS avg_mangabaka_rating,
    round(corr(toFloat64(s.rating_normalized), rating), 3) AS correlation
FROM mangabaka_series
ARRAY JOIN sources AS s
WHERE state = 'active' AND s.rating_normalized IS NOT NULL AND rating IS NOT NULL
GROUP BY s.site
ORDER BY series_rated DESC;
