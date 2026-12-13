-- Total sales by city, joining the fact table to the location dimension.
SELECT l.city, l.state, round(sum(f.sales_amount)) AS total_sales, sum(f.quantity) AS units
FROM coffeeshop_fact_sales_500m AS f
JOIN coffeeshop_dim_locations AS l ON f.location_id = l.location_id
GROUP BY l.city, l.state
ORDER BY total_sales DESC
LIMIT 1000;
