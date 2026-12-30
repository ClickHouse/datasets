-- Open pull requests whose reviewers were unassigned by a bot the most times. Across the organization:
-- the bot takes a reviewer off the pull request after a long time without activity.
--
-- Counts unassignments, so a person assigned again and unassigned again counts twice. The author is
-- not a reviewer and is left out.
WITH open_pull_requests AS
(
    SELECT repo, number, title, author, is_draft, created_at, updated_at, assignees
    FROM clickhouse_github_issues FINAL
    WHERE type = 'PullRequest' AND state = 'OPEN'
)
SELECT
    count() AS times_unassigned,
    uniqExact(e.target) AS reviewers,
    arrayStringConcat(arrayDistinct(arrayMap(x -> x.2, arraySort(groupArray((e.time, e.target))))), ', ') AS who,
    max(e.time) AS last_unassigned,
    p.repo AS repo,
    p.number AS number,
    any(p.title) AS title,
    any(p.author) AS author,
    any(p.is_draft) AS is_draft,
    any(p.created_at) AS created_at,
    any(p.updated_at) AS updated_at,
    arrayStringConcat(any(p.assignees), ', ') AS assigned_now
FROM clickhouse_github_events AS e FINAL
INNER JOIN open_pull_requests AS p ON e.repo = p.repo AND e.number = p.number
WHERE (e.repo, e.number) IN (SELECT repo, number FROM open_pull_requests)
    AND e.type = 'unassigned'
    AND e.target NOT IN ('', p.author)
    AND (e.actor IN (SELECT login FROM clickhouse_github_users WHERE type = 'Bot') OR startsWith(e.actor, 'robot-'))
GROUP BY repo, number
ORDER BY times_unassigned DESC, last_unassigned DESC
LIMIT 1000;
