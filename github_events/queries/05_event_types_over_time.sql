-- Monthly event volume by type: the growth of GitHub since 2011.
SELECT toStartOfMonth(created_at) AS month, event_type, count() AS c FROM github_events WHERE event_type IN ('PushEvent', 'PullRequestEvent', 'IssuesEvent', 'WatchEvent') GROUP BY month, event_type ORDER BY month, event_type;
