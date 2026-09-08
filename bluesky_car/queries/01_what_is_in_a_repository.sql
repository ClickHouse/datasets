-- What people's repositories actually hold. Likes and follows dominate by a wide margin; posts are a
-- small minority of the records anyone carries.
SELECT
    collection,
    count() AS records,
    uniqExact(did) AS repositories,
    round(count() / uniqExact(did), 1) AS per_repository
FROM bluesky_car_records
GROUP BY collection
ORDER BY records DESC
LIMIT 25;
