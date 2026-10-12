-- Are popular sites faster? `rank` is the top-N bucket an origin falls into, not a position.
SELECT rank AS top_n_bucket, count() AS origins,
       round(100 * avg(arraySum(arrayFilter((d, e) -> e <= 2500,
             largest_contentful_paint.density, largest_contentful_paint.end))), 1) AS pct_good_lcp
FROM crux_origins
WHERE rank IS NOT NULL AND length(largest_contentful_paint.density) > 0
  AND month = (SELECT max(month) FROM crux_origins)
GROUP BY rank ORDER BY rank;
