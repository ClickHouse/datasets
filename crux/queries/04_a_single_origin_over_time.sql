-- One origin's eight-year history, which is the question the whole archive exists for and the
-- one the bloom filter on `origin` is there to make cheap.
SELECT month, form_factor,
       round(100 * arraySum(arrayFilter((d, e) -> e <= 2500,
             largest_contentful_paint.density, largest_contentful_paint.end)), 1) AS pct_good_lcp,
       round(100 * arraySum(arrayFilter((d, e) -> e <= 0.1,
             cumulative_layout_shift.density, cumulative_layout_shift.end)), 1) AS pct_good_cls
FROM crux_origins
WHERE origin = 'https://www.wikipedia.org' AND length(largest_contentful_paint.density) > 0
ORDER BY month, form_factor;
