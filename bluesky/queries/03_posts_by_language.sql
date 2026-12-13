-- Languages of posts in the last day.
SELECT arrayJoin(data.commit.record.langs.:`Array(String)`) AS lang, count() AS posts FROM bluesky WHERE time >= now() - INTERVAL 1 DAY AND data.commit.collection.:String = 'app.bsky.feed.post' AND data.commit.operation.:String = 'create' GROUP BY lang ORDER BY posts DESC LIMIT 1000;
