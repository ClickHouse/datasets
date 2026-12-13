-- Repositories with the most new stars in the last 30 days.
SELECT repo_name, count() AS stars FROM github_events WHERE event_type = 'WatchEvent' AND created_at >= now() - INTERVAL 30 DAY GROUP BY repo_name ORDER BY stars DESC LIMIT 1000;
