-- Lightning flashes per hour over the last 3 days.
SELECT toStartOfHour(timestamp) AS hour, count() AS flashes, round(sum(energy) * 1e6) AS energy_uJ FROM glm_lightning WHERE timestamp >= now() - INTERVAL 3 DAY GROUP BY hour ORDER BY hour;
