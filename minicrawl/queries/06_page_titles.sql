-- Full-text search over the HTML of every crawl since 2024 (case-insensitive, answered by the text index): pages mentioning ClickHouse, and when.
SELECT domain, min(date) AS first_seen, max(date) AS last_seen, argMax(title, date) AS title FROM minicrawl WHERE hasToken(converted_content, 'ClickHouse') GROUP BY domain ORDER BY first_seen LIMIT 1000;
