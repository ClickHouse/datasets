-- The newest reactions. With what was reacted to - the issue or pull request itself, or a comment - and
-- whose it is.
--
-- A reaction that was taken back stays in the table with `removed = 1`; this feed shows only the ones
-- still there.
SELECT
    r.created_at,
    r.repo,
    r.number,
    r.user,
    transform(r.content, ['THUMBS_UP', 'THUMBS_DOWN', 'LAUGH', 'HOORAY', 'CONFUSED', 'HEART', 'ROCKET', 'EYES'],
              ['👍', '👎', '😄', '🎉', '😕', '❤️', '🚀', '👀'], r.content) AS reaction,
    r.subject_type,
    if(c.author != '', c.author, i.author) AS reacted_to,
    i.title,
    left(c.body, 300) AS comment
FROM clickhouse_github_reactions AS r FINAL
LEFT JOIN
(
    SELECT repo, number, title, author FROM clickhouse_github_issues FINAL
) AS i USING (repo, number)
LEFT JOIN
(
    SELECT id, author, body FROM clickhouse_github_comments FINAL
    WHERE id IN (SELECT subject_id FROM clickhouse_github_reactions WHERE created_at >= now() - INTERVAL 30 DAY)
) AS c ON c.id = r.subject_id
WHERE r.removed = 0 AND r.created_at >= now() - INTERVAL 30 DAY
ORDER BY r.created_at DESC
LIMIT 1000;
