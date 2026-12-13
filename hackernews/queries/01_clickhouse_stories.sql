-- Top stories about ClickHouse. `hasToken` reads the text index on `title`; ILIKE would not,
-- and would scan every title ever posted. It splits on non-letters, so "ClickHouse-based" counts.
SELECT time, score, descendants, title, url, 'https://news.ycombinator.com/item?id=' || toString(id) AS hn_url
FROM hackernews FINAL
WHERE type = 'story' AND hasToken(title, 'ClickHouse')
ORDER BY score DESC LIMIT 1000;
