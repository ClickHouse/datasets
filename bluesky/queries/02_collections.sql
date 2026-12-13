-- Which record types dominate (posts, likes, follows, reposts, ...).
SELECT data.commit.collection.:String AS collection, data.commit.operation.:String AS op, count() AS c FROM bluesky WHERE time >= now() - INTERVAL 1 DAY GROUP BY collection, op ORDER BY c DESC LIMIT 1000;
