-- Products whose reviews most often contain the word "awful" (full scan of 151 M review bodies).
SELECT product_id, any(product_title), round(avg(star_rating), 2) AS stars, count() AS c
FROM amazon_reviews WHERE position(review_body, 'awful') > 0
GROUP BY product_id ORDER BY c DESC LIMIT 20;
