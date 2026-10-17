-- The duck curve, measured. California's net load - demand minus solar and wind - collapses in
-- the middle of the day and then climbs several gigawatts in three hours as the sun goes down.
-- Hours are UTC; subtract 7 or 8 for Pacific time.
SELECT toHour(time) AS utc_hour,
       round(avg(demand)) AS demand_mw,
       round(avg(solar)) AS solar_mw,
       round(avg(demand - solar - wind)) AS net_load_mw
FROM (
    SELECT time,
           sumIf(value, measure = 'D') AS demand,
           sumIf(value, measure = 'NG' AND fuel = 'SUN') AS solar,
           sumIf(value, measure = 'NG' AND fuel = 'WND') AS wind
    FROM eia930
    WHERE ba = 'CISO' AND subregion = '' AND value IS NOT NULL
      AND time >= '2025-06-01' AND time < '2025-07-01'
    GROUP BY time
)
GROUP BY utc_hour
ORDER BY utc_hour;
