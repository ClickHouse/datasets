-- The most active human-looking users of the last year (excluding obvious bots).
SELECT actor_login, count() AS events, uniq(repo_name) AS repos FROM github_events WHERE created_at >= now() - INTERVAL 1 YEAR AND actor_login NOT LIKE '%[bot]' AND actor_login NOT LIKE '%-bot' GROUP BY actor_login ORDER BY events DESC LIMIT 1000;
