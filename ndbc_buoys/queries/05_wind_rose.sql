-- A wind rose for one buoy: how often the wind blows from each of sixteen directions, and how hard.
SELECT
    ['N','NNE','NE','ENE','E','ESE','SE','SSE','S','SSW','SW','WSW','W','WNW','NW','NNW'][
        toUInt8(round(wind_dir / 22.5)) % 16 + 1] AS direction,
    count() AS readings,
    round(avg(wind_speed), 1) AS mean_ms,
    round(max(wind_speed), 1) AS max_ms,
    bar(count(), 0, max(count()) OVER (), 40) AS chart
FROM ndbc_observations
WHERE station = '46001' AND wind_dir IS NOT NULL AND wind_speed IS NOT NULL
GROUP BY direction
ORDER BY readings DESC;
