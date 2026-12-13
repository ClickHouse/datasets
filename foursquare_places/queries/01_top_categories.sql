-- The most common place categories.
SELECT category, count() AS places FROM foursquare_places WHERE category != '' GROUP BY category ORDER BY places DESC LIMIT 1000;
