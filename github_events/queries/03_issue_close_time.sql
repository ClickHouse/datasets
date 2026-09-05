-- Median time to close an issue in a repository, per year.
SELECT toYear(closed_at) AS year, count() AS closed_issues, round(median(dateDiff('hour', created_at, closed_at)) / 24, 1) AS median_days
FROM (SELECT number, min(created_at) AS created_at, max(closed_at) AS closed_at FROM github_events WHERE repo_name = 'ClickHouse/ClickHouse' AND event_type = 'IssuesEvent' GROUP BY number HAVING closed_at > created_at)
GROUP BY year ORDER BY year;
