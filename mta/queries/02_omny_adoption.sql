-- How fast OMNY replaced the MetroCard. The share of subway and bus entries paid by tapping a card or phone, per month since OMNY's launch in 2019.
SELECT
    month,
    round(100 * sumIf(subway, payment_method = 'omny') / sum(subway), 1) AS subway_omny_pct,
    round(100 * sumIf(bus, payment_method = 'omny') / sum(bus), 1) AS bus_omny_pct,
    bar(subway_omny_pct, 0, 100, 50) AS subway_bar
FROM
(
    SELECT toStartOfMonth(transit_timestamp) AS month, payment_method, sum(ridership) AS subway, 0 AS bus
    FROM mta_subway_hourly_ridership WHERE transit_timestamp >= '2019-06-01' GROUP BY ALL
    UNION ALL
    SELECT toStartOfMonth(transit_timestamp), payment_method, 0, sum(ridership)
    FROM mta_bus_hourly_ridership WHERE transit_timestamp >= '2019-06-01' GROUP BY ALL
)
GROUP BY month
ORDER BY month;
