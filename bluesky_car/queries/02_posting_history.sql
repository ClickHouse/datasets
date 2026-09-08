-- How far back the mirror reaches. This is the thing the firehose cannot give you: a repository holds
-- everything the account still has, so the record goes back to its first post rather than to the day
-- the collector was switched on.
SELECT
    toStartOfMonth(created_at) AS month,
    count() AS posts,
    uniqExact(did) AS authors,
    bar(count(), 0, max(count()) OVER (), 60) AS chart
FROM bluesky_car_records
WHERE collection = 'app.bsky.feed.post'
  AND created_at BETWEEN '2022-11-01' AND now()
GROUP BY month
ORDER BY month;
