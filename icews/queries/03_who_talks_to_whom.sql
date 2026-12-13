-- The busiest country pairs of the whole ICEWS record, with how cooperative their relationship
-- reads on the Goldstein scale (+10 most cooperative, -10 most hostile).
--
-- Volume follows newsworthiness and the news sources ICEWS licensed: these are the relationships
-- the English-language press wrote about most, not necessarily the most consequential ones.
SELECT
    source_country,
    target_country,
    count() AS events,
    round(avg(intensity), 2) AS mean_goldstein,
    round(countIf(intensity < 0) / events, 3) AS hostile_share
FROM icews_events
WHERE source_country != '' AND target_country != '' AND source_country != target_country
GROUP BY source_country, target_country
ORDER BY events DESC
LIMIT 1000;
