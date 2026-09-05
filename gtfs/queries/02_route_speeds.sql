-- Average reported speed per route over the last day.
SELECT route_id, round(avg(speed) * 3.6, 1) AS avg_kmh, uniq(vehicle_id) AS vehicles FROM gtfs_vehicle_positions WHERE timestamp >= now() - INTERVAL 1 DAY AND speed > 0 GROUP BY route_id ORDER BY vehicles DESC LIMIT 20;
