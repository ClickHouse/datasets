-- The ten most helpful reviews (served by the helpful_votes projection).
SELECT product_title, review_headline, helpful_votes FROM amazon_reviews ORDER BY helpful_votes DESC LIMIT 10;
