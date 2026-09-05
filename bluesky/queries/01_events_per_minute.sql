-- Firehose volume per minute over the last hour.
SELECT toStartOfMinute(time) AS minute, count() AS events FROM bluesky WHERE time >= now() - INTERVAL 1 HOUR GROUP BY minute ORDER BY minute;
