-- How to find a series: search the label, then pick the metric you want.
--
-- The same quantity is published several ways and each is its own series with its own code.
-- Personal consumption expenditures exist as current dollars, chained dollars, a price index, a
-- quantity index, a share of the total and as percent changes of most of those. `metric` and
-- `calculation` are the two halves of "what kind of number is this", and adding a level to a
-- percent change is the easy mistake that nothing in the value will stop.
SELECT
    series,
    label,
    metric,
    calculation,
    default_scale,
    parents
FROM bea_series
WHERE label = 'Personal consumption expenditures'
ORDER BY series;
