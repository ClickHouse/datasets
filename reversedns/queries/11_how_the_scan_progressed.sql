-- The scan as an event rather than a result. `time` is when each individual address was looked
-- up, so bucketing by hour reconstructs the ten days the crawl took and how fast it ran - the
-- single machine behind it managed a few million lookups an hour against Cloudflare's resolver.
SELECT toStartOfHour(time) AS hour,
       count() AS lookups,
       bar(count(), 0, 12000000, 60) AS rate
FROM reversedns
GROUP BY hour
ORDER BY hour;
