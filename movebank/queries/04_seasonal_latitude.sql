-- Migration as a single number: the mean latitude of a species by month of the year.
SELECT
    taxon,
    round(avgIf(lat, toMonth(time) = 1), 1) AS jan,
    round(avgIf(lat, toMonth(time) = 4), 1) AS apr,
    round(avgIf(lat, toMonth(time) = 7), 1) AS jul,
    round(avgIf(lat, toMonth(time) = 10), 1) AS oct,
    round(abs(jul - jan), 1) AS summer_winter_shift,
    count() AS fixes
FROM movebank_events
WHERE taxon != '' AND lat > 0
GROUP BY taxon
HAVING fixes > 100000
ORDER BY summer_winter_shift DESC
LIMIT 25;
