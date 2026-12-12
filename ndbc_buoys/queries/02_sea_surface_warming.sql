-- Mean sea surface temperature by year, over the buoys that have reported continuously since 1990.
-- Restricting to a fixed set of stations matters: the network grew, and averaging over whatever
-- happened to be reporting would measure the network rather than the ocean.
WITH long_running AS (
    SELECT station FROM ndbc_observations
    WHERE water_temp IS NOT NULL
    GROUP BY station
    HAVING min(time) < '1990-01-01' AND max(time) > now() - INTERVAL 1 YEAR
)
SELECT toYear(time) AS year, round(avg(water_temp), 3) AS mean_sst, count() AS readings
FROM ndbc_observations
WHERE station IN long_running AND water_temp IS NOT NULL AND year >= 1990
GROUP BY year
ORDER BY year
FORMAT Chart
SETTINGS chart_y = 'mean_sst';
