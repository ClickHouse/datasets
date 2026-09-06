-- When coffee is bought: share of sales by season and time of day.
SELECT season, time_of_day, round(sum(sales_amount)) AS total_sales,
       bar(sum(sales_amount), 0, max(sum(sales_amount)) OVER (), 50) AS chart
FROM coffeeshop_fact_sales_500m
GROUP BY season, time_of_day
ORDER BY season, total_sales DESC;
