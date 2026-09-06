-- Margin per product, joining sales to the versioned product catalogue on the price valid that day.
SELECT p.category, p.name,
       sum(f.quantity) AS units,
       round(sum(f.sales_amount)) AS revenue,
       round(sum(f.quantity * (p.standard_price - p.standard_cost))) AS theoretical_margin
FROM coffeeshop_fact_sales_500m AS f
JOIN coffeeshop_dim_products AS p ON f.product_name = p.name AND f.order_date BETWEEN p.from_date AND p.to_date
GROUP BY p.category, p.name
ORDER BY theoretical_margin DESC;
