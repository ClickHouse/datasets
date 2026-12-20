-- The newest comments across the organization. All repositories of ClickHouse on GitHub, each comment
-- with the title of the issue, pull request or discussion it was written on.
--
-- Bots (GitHub Apps, and the `robot-*` accounts of the CI) are left out, and so are reviews submitted
-- without text. A comment edited later shows its current text.
SELECT
    c.created_at,
    c.repo,
    c.number,
    i.title,
    c.author,
    c.type,
    c.body
FROM clickhouse_github_comments AS c FINAL
LEFT JOIN
(
    SELECT repo, number, title FROM clickhouse_github_issues FINAL
) AS i USING (repo, number)
WHERE c.created_at >= now() - INTERVAL 30 DAY
    AND c.deleted = 0 AND c.body != ''
    AND c.author NOT IN (SELECT login FROM clickhouse_github_users WHERE type = 'Bot')
    AND NOT startsWith(c.author, 'robot-')
ORDER BY c.created_at DESC
LIMIT 1000;
