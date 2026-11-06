-- The device gap, the largest single effect in web performance: the mean largest contentful
-- paint by form factor, over the newest month in the table.
--
-- Two things this query has to get right, and the obvious way of writing it gets both wrong.
--
-- The densities do not sum to one. CrUX publishes a histogram per origin, and the bins that
-- reach the table average 0.80 of the distribution on phones, 0.46 on desktop and 0.049 on
-- tablets. So `sum(start * density)` is not a mean - it is a mean scaled by however much of the
-- distribution happens to be present, which made tablets look sixteen times faster than
-- desktops rather than slightly slower. Divide by `sum(density)`.
--
-- And the per-origin figure has to be aggregated. The histogram arrays belong to a row, so the
-- expression over them is a row expression; `avg()` around it is what turns 18 million origins
-- into one number per form factor.
--
-- One month, not the whole history: the table is 2.21 billion rows on object storage, and the
-- newest month alone is 18 million of them.
SELECT form_factor,
       count() AS origins,
       round(avg(arraySum(arrayMap((s, d) -> s * d, largest_contentful_paint.start,
                                   largest_contentful_paint.density))
                 / arraySum(largest_contentful_paint.density))) AS mean_lcp_ms
FROM crux_origins
WHERE month = (SELECT max(month) FROM crux_origins)
  AND arraySum(largest_contentful_paint.density) > 0
  AND form_factor != ''
GROUP BY form_factor
ORDER BY mean_lcp_ms;
