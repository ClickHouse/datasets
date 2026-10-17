-- The continent's heartbeat. Market schedules step on the quarter-hour, generators ramp to follow
-- them, and because the ramps are linear and the demand curve is not, the frequency swings in a
-- sawtooth around the boundary. This is the deterministic frequency deviation, and it is
-- invisible at minute resolution.
SELECT toSecond(time) + 60 * (toMinute(time) % 15) AS second_into_quarter_hour,
       round(avg(hz), 4) AS mean_hz,
       round(stddevPop(hz), 4) AS sd_hz
FROM energy_charts_frequency
WHERE time >= '2025-01-01'
GROUP BY second_into_quarter_hour
ORDER BY second_into_quarter_hour;
