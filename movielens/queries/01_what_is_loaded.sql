-- What each MovieLens release holds.
--
-- Eight samples of one service, taken between 1998 and 2023. ml-100k and ml-1m are the small
-- classics with demographics; ml-20m, ml-25m and ml-32m are the stable benchmarks; ml-latest is
-- the larger, unfrozen sample and ml-latest-small a 610-user slice of it for teaching. User ids
-- are per release, so the user counts do not add up across rows - the same people recur.
SELECT
    release,
    count() AS ratings,
    uniqExact(user_id) AS users,
    uniqExact(movie_id) AS films_rated,
    round(avg(rating), 3) AS mean_rating,
    toDate(min(timestamp)) AS first,
    toDate(max(timestamp)) AS last
FROM movielens_ratings
GROUP BY release
ORDER BY ratings;
