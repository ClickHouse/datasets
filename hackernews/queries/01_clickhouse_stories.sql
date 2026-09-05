-- Top stories about ClickHouse.
SELECT time, score, descendants, title, url, 'https://news.ycombinator.com/item?id=' || toString(id) AS hn_url
FROM hackernews FINAL
WHERE type = 'story' AND title ILIKE '%ClickHouse%'
ORDER BY score DESC LIMIT 10;
