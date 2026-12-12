-- The web's Largest Contentful Paint over eight years, as the share of origins passing the
-- "good" threshold of 2.5 s. Computed from the histogram rather than a published p75: sum the
-- densities of every bin that ends at or below 2500 ms.
SELECT month,
       count() AS origins,
       round(100 * avg(arraySum(arrayFilter((d, e) -> e <= 2500,
             largest_contentful_paint.density, largest_contentful_paint.end))), 1) AS pct_good_lcp
FROM crux_origins
WHERE length(largest_contentful_paint.density) > 0 AND form_factor = 'phone'
GROUP BY month ORDER BY month
FORMAT Chart
SETTINGS chart_y = 'pct_good_lcp';
