-- The trace of one vehicle over the last hours.
SELECT timestamp, lat, lon, route_id, speed FROM gtfs_vehicle_positions WHERE vehicle_id = (SELECT vehicle_id FROM gtfs_vehicle_positions WHERE timestamp >= now() - INTERVAL 1 HOUR LIMIT 1) ORDER BY timestamp DESC LIMIT 1000;
