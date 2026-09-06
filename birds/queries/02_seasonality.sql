-- Migration seen from the data: when a species is reported, week by week, in the northern hemisphere.
SELECT
    toWeek(date) AS week,
    countIf(vernacularname = 'Barn Swallow') AS barn_swallow,
    countIf(vernacularname = 'Common Cuckoo') AS common_cuckoo,
    countIf(vernacularname = 'European Robin') AS european_robin,
    bar(barn_swallow, 0, max(barn_swallow) OVER (), 40) AS swallow_chart
FROM birds
WHERE lat > 0 AND date >= '2015-01-01'
GROUP BY week
ORDER BY week;
