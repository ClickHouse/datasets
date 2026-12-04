-- The day MovieLens started taking half stars, and what it did to the five-star rating.
--
-- The first half-star rating in ml-32m is at 2003-02-18 21:34. Before that every rating is a
-- whole number; within a year about 44% of ratings are halves, and the share of fives falls
-- from about a fifth to under a tenth - people who would have given a 5 give a 4.5. The mean
-- barely moves. That is why ml-100k and ml-1m, both cut before February 2003, have whole stars
-- only, and why a model trained on one interface and tested on the other is not comparing like
-- with like.
SELECT
    toYear(timestamp) AS year,
    count() AS ratings,
    round(avg(rating), 3) AS mean,
    round(countIf(rating != floor(rating)) / count(), 3) AS half_stars,
    round(countIf(rating = 5) / count(), 3) AS fives
FROM movielens_ratings
WHERE release = 'ml-32m'
GROUP BY year
ORDER BY year;
