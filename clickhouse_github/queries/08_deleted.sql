-- What was deleted: comments that a later read of their thread no longer found (with the text
-- they had), and - once webhooks are flowing - deletions GitHub announced itself.
SELECT time, source, type, repo, number, actor, substring(replaceAll(body, '\n', ' '), 1, 150) AS text
FROM clickhouse_github_events FINAL
WHERE type IN ('comment_deleted', 'reaction_removed') OR type LIKE '%.deleted'
ORDER BY time DESC
LIMIT 1000;
