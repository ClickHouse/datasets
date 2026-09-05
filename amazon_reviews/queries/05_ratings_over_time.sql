-- Average star rating and review volume per year.
SELECT toYear(review_date) AS year, count() AS reviews, round(avg(star_rating), 3) AS avg_stars, round(avg(verified_purchase) * 100, 1) AS verified_percent
FROM amazon_reviews GROUP BY year ORDER BY year;
