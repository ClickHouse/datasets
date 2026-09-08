-- How much of the network is conversation rather than broadcast: a post with a `reply` is an answer
-- to something, and the parent URI says whose.
SELECT
    countIf(empty(record.reply.parent.uri::String)) AS top_level,
    countIf(notEmpty(record.reply.parent.uri::String)) AS replies,
    round(countIf(notEmpty(record.reply.parent.uri::String)) / count(), 3) AS reply_share
FROM bluesky_car_records
WHERE collection = 'app.bsky.feed.post';
