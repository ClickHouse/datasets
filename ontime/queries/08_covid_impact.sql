-- Monthly flights and cancellation rate around the pandemic.
SELECT toStartOfMonth(FlightDate) AS month, count() AS flights, round(avg(Cancelled) * 100, 1) AS cancelled_percent FROM ontime WHERE FlightDate BETWEEN '2019-01-01' AND '2022-12-31' GROUP BY month ORDER BY month
FORMAT Chart
SETTINGS chart_y = 'flights';
