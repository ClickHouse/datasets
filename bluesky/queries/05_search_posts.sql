-- Recent posts mentioning ClickHouse.
SELECT time, data.did AS did, data.commit.record.text AS text FROM bluesky WHERE time >= now() - INTERVAL 7 DAY AND data.commit.collection = 'app.bsky.feed.post' AND data.commit.record.text.:String ILIKE '%clickhouse%' ORDER BY time DESC LIMIT 1000;
