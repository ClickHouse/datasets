-- Products with the most reviews.
SELECT any(product_title), count() AS reviews FROM amazon_reviews GROUP BY product_id ORDER BY reviews DESC LIMIT 1000;
