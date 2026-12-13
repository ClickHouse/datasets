-- The hottest hours recorded in the last year.
SELECT timestamp, name, station, temperature, lat, lon FROM ghcnh WHERE timestamp >= now() - INTERVAL 1 YEAR AND temperature IS NOT NULL ORDER BY temperature DESC LIMIT 1000;
