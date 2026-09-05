-- Total votes per product category (fast: the category is in the primary key).
SELECT product_category, sum(total_votes) AS votes FROM amazon_reviews GROUP BY product_category ORDER BY votes DESC;
