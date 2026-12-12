-- A seven-day rolling average of daily sales per city (the first query of the versions benchmark).
SELECT f.order_date, l.city, sum(f.sales_amount) AS total_sales,
       avg(sum(f.sales_amount)) OVER (PARTITION BY l.city ORDER BY f.order_date ROWS BETWEEN 6 PRECEDING AND CURRENT ROW) AS rolling_7day_avg
FROM coffeeshop_fact_sales_500m AS f
JOIN coffeeshop_dim_locations AS l ON f.location_id = l.location_id
WHERE l.city = 'Austin'
GROUP BY f.order_date, l.city
ORDER BY f.order_date
LIMIT 1000
FORMAT Chart
SETTINGS chart_y = 'rolling_7day_avg';
