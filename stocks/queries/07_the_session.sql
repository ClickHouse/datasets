-- Why `time` is stored as US Eastern although the source never says so. Quotes appear at nine,
-- thicken through the afternoon, and stop at four - the New York session, in local time, with a
-- thin tail of after-hours prints.
SELECT
    toHour(time) AS hour,
    count() AS quotes,
    bar(count(), 0, 5000000, 60) AS chart
FROM stocks_intraday
GROUP BY hour
ORDER BY hour;
