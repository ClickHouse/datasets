-- The best selling product of each month.
WITH monthly AS (
    SELECT toStartOfMonth(order_date) AS sales_month, product_name, sum(sales_amount) AS total_sales
    FROM coffeeshop_fact_sales_500m
    GROUP BY sales_month, product_name
)
SELECT sales_month, product_name, round(total_sales) AS total_sales
FROM (SELECT *, rank() OVER (PARTITION BY sales_month ORDER BY total_sales DESC) AS r FROM monthly)
WHERE r = 1
ORDER BY sales_month;
