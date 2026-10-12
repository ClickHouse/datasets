-- The device gap, the largest single effect in web performance, measured as the median bin of
-- the LCP distribution per form factor.
SELECT form_factor, month,
       count() AS origins,
       round(arrayAvg(arrayMap((s, d) -> s * d, largest_contentful_paint.start,
                               largest_contentful_paint.density)) * length(largest_contentful_paint.start)) AS mean_lcp_ms
FROM crux_origins
WHERE length(largest_contentful_paint.density) > 0 AND form_factor != ''
  AND month >= toDate('2024-01-01')
GROUP BY form_factor, month ORDER BY month, form_factor;
