-- Hour-of-day posting pattern over the last 7 days (UTC).
SELECT toHour(time) AS hour, count() AS posts, bar(posts, 0, 500000, 40) FROM bluesky WHERE time >= now() - INTERVAL 7 DAY AND data.commit.collection.:String = 'app.bsky.feed.post' AND data.commit.operation.:String = 'create' GROUP BY hour ORDER BY hour;
