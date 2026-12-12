-- Everything ever put into orbit, by the year it launched. The 2020s are not like the rest.
SELECT
    toYear(launch_date) AS year,
    countIf(object_type = 'PAY') AS payloads,
    countIf(object_type = 'R/B') AS rocket_bodies,
    countIf(object_type = 'DEB') AS debris,
    count() AS total
FROM celestrak_satcat
WHERE launch_date > toDate32('1957-01-01')
GROUP BY year ORDER BY year
FORMAT Chart
SETTINGS chart_y = 'payloads, rocket_bodies, debris';
