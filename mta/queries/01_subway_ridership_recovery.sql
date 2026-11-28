-- Subway entries per month since 2017, as a share of the 2019 monthly average. The collapse of April 2020 and the long climb back.
SELECT
    toStartOfMonth(transit_timestamp) AS month,
    sum(ridership) AS entries,
    round(100 * entries / (SELECT sum(ridership) / 12 FROM mta_subway_hourly_ridership WHERE toYear(transit_timestamp) = 2019)) AS pct_of_2019,
    bar(pct_of_2019, 0, 120, 60) AS bar
FROM mta_subway_hourly_ridership
GROUP BY month
ORDER BY month;
