-- Mean wind speed per station over the last 30 days, the windiest first.
SELECT station, any(name) AS name, any(lat), any(lon), round(avg(wind_speed), 1) AS mean_wind_ms, count() AS obs FROM ghcnh WHERE timestamp >= now() - INTERVAL 30 DAY AND wind_speed IS NOT NULL GROUP BY station HAVING obs > 500 ORDER BY mean_wind_ms DESC LIMIT 1000;
