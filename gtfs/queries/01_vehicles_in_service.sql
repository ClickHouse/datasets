-- Vehicles in service per 15 minutes over the last day.
SELECT toStartOfFifteenMinutes(timestamp) AS t, feed, uniq(vehicle_id) AS vehicles FROM gtfs_vehicle_positions WHERE timestamp >= now() - INTERVAL 1 DAY GROUP BY t, feed ORDER BY t
FORMAT Chart
SETTINGS chart_series = 'feed';
