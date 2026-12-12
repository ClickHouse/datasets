-- How much of each day the archive actually captured: seconds of chyron per channel per month as a
-- share of the seconds in that month. Outages show as dips; months with no files at all (spring and
-- summer 2021, October 2024) are simply missing rows. Read this before drawing a trend.
SELECT
    toStartOfMonth(time) AS month,
    channel,
    round(sum(duration) / (dateDiff('second', month, month + INTERVAL 1 MONTH)) * 100, 1) AS pct_captured,
    count() AS readings
FROM third_eye_chyrons
GROUP BY month, channel
ORDER BY month, channel
FORMAT Chart
SETTINGS chart_y = 'pct_captured';
