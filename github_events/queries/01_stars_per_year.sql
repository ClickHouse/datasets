-- Stars received by the most starred repositories, per year.
SELECT repo_name, toYear(created_at) AS year, count() AS stars
FROM github_events WHERE event_type = 'WatchEvent' AND repo_name IN ('ClickHouse/ClickHouse', 'duckdb/duckdb', 'apache/spark', 'elastic/elasticsearch')
GROUP BY repo_name, year ORDER BY repo_name, year;
