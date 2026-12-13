-- The busiest subway stations of the last full year. Entries per station complex, and the busiest hour of a weekday there.
SELECT
    station_complex,
    borough,
    sum(hour_entries) AS entries,
    argMax(hour, weekday_entries) AS busiest_weekday_hour,
    bar(entries, 0, 70000000, 40) AS bar
FROM
(
    SELECT station_complex, borough, toHour(transit_timestamp) AS hour,
           sum(ridership) AS hour_entries, sumIf(ridership, toDayOfWeek(transit_timestamp) <= 5) AS weekday_entries
    FROM mta_subway_hourly_ridership
    WHERE toYear(transit_timestamp) = toYear(now()) - 1
    GROUP BY station_complex, borough, hour
)
GROUP BY station_complex, borough
ORDER BY entries DESC
LIMIT 1000;
