-- Who reviews the pull requests of GroeneAI. `groeneai` is an AI agent account with 21 thousand pull
-- requests; per reviewer: reviews by verdict, line comments, and how many of its pull requests they
-- merged. Bots (GitHub Apps such as the AI reviewers, and the CI's `robot-*` accounts) are left out.
SELECT
    e.actor AS reviewer,
    uniqExact(e.repo, e.number) AS pull_requests,
    countIf(e.type = 'reviewed' AND e.state = 'APPROVED') AS approved,
    countIf(e.type = 'reviewed' AND e.state = 'CHANGES_REQUESTED') AS changes_requested,
    countIf(e.type = 'reviewed' AND e.state = 'COMMENTED') AS commented,
    countIf(e.type = 'review_commented') AS line_comments,
    uniqExactIf(e.repo, e.number, i.merged_by = e.actor) AS merged
FROM clickhouse_github_events AS e FINAL
INNER JOIN
(
    SELECT repo, number, merged_by FROM clickhouse_github_issues FINAL
    WHERE type = 'PullRequest' AND author = 'groeneai'
) AS i USING (repo, number)
WHERE e.type IN ('reviewed', 'review_commented') AND e.actor != 'groeneai'
    AND e.actor NOT IN (SELECT login FROM clickhouse_github_users WHERE type = 'Bot')
    AND NOT startsWith(e.actor, 'robot-')
GROUP BY reviewer
ORDER BY pull_requests DESC
LIMIT 1000;
