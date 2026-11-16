-- How often is ClickHouse mentioned in stories and comments, per month. Both columns carry a
-- text index and `hasToken` reads them; LIKE and ILIKE do not. See the top-level README.
SELECT toStartOfMonth(time) AS month, count() AS mentions, bar(mentions, 0, 200, 40)
FROM hackernews
WHERE hasToken(title, 'ClickHouse') OR hasToken(text, 'ClickHouse')
GROUP BY month ORDER BY month;
