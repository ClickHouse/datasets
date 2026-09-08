-- The languages people declare on their posts. `langs` is set by the client, so it says what the
-- posting app believed rather than what the text is.
SELECT
    arrayJoin(record.langs::Array(String)) AS lang,
    count() AS posts,
    uniqExact(did) AS authors
FROM bluesky_car_records
WHERE collection = 'app.bsky.feed.post'
GROUP BY lang
ORDER BY posts DESC
LIMIT 25;
