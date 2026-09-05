-- How often is ClickHouse mentioned in stories and comments, per month.
SELECT toStartOfMonth(time) AS month, count() AS mentions, bar(mentions, 0, 200, 40)
FROM hackernews
WHERE title ILIKE '%ClickHouse%' OR text ILIKE '%ClickHouse%'
GROUP BY month ORDER BY month;
