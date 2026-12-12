-- Lightning flashes per hour over the last 3 days of data.
SELECT toStartOfHour(timestamp) AS hour, count() AS flashes, round(sum(energy) * 1e6) AS energy_uJ FROM glm_lightning WHERE timestamp >= (SELECT max(timestamp) FROM glm_lightning) - INTERVAL 3 DAY GROUP BY hour ORDER BY hour
FORMAT Chart
SETTINGS chart_y = 'flashes';
