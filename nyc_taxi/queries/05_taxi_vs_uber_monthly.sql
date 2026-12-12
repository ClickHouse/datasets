-- Monthly trips: yellow taxis vs. high-volume for-hire vehicles (Uber/Lyft), since 2019.
SELECT month, sum(yellow) AS yellow, sum(fhvhv) AS uber_lyft_via
FROM
(
    SELECT toStartOfMonth(pickup_datetime) AS month, count() AS yellow, 0 AS fhvhv FROM nyc_taxi_yellow WHERE pickup_datetime >= '2019-02-01' GROUP BY month
    UNION ALL
    SELECT toStartOfMonth(pickup_datetime) AS month, 0, count() FROM nyc_taxi_fhvhv GROUP BY month
)
GROUP BY month ORDER BY month
FORMAT Chart;
