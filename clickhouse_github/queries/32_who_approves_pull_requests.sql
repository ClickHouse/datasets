-- Who approves the pull requests of alexey-milovidov. In all repositories of the organization; change
-- the login to see anyone else's.
--
-- Per approver: the pull requests approved, their share among all pull requests of the author with an
-- approval counted here, how many the approver was the first to approve, how many they also merged,
-- the lines changed in them, and the first and the last approval. A pull request approved several
-- times by one person counts once. An approval dismissed later is not counted, because GitHub
-- replaces its state. Backports and cherry picks, bots (GitHub Apps and the CI's `robot-*` accounts)
-- and AI agents are left out.
WITH
'alexey-milovidov' AS pr_author,
approvals AS
(
    SELECT
        e.repo AS repo,
        e.number AS number,
        e.actor AS approver,
        min(e.time) AS approved_at,
        any(i.merged_by) AS merged_by,
        any(i.lines) AS lines
    FROM clickhouse_github_events AS e FINAL
    INNER JOIN
    (
        SELECT repo, number, merged_by, additions + deletions AS lines
        FROM clickhouse_github_issues FINAL
        WHERE type = 'PullRequest' AND author = pr_author AND NOT match(title, '^(Backport|Cherry pick)')
    ) AS i USING (repo, number)
    WHERE e.type = 'reviewed' AND e.state = 'APPROVED' AND e.actor NOT IN ('', pr_author)
        AND e.actor NOT IN (SELECT login FROM clickhouse_github_users WHERE type = 'Bot')
        AND NOT startsWith(e.actor, 'robot-')
        AND e.actor NOT IN ('groeneai', 'snelheidai', 'oranjeai', 'clickgapai', 'polyglotAI-bot', 'nerveai',
                            'neuroalexey', 'loomsai', 'connectorsec', 'codecov-commenter', 'golangcibot')
    GROUP BY repo, number, approver
)
SELECT
    approver,
    count() AS approved,
    round(100 * approved / (SELECT uniqExact(repo, number) FROM approvals), 2) AS approved_pct,
    countIf((repo, number, approved_at) IN (SELECT repo, number, min(approved_at) FROM approvals GROUP BY repo, number)) AS approved_first,
    countIf(merged_by = approver) AS also_merged,
    sum(lines) AS lines_changed,
    min(approved_at) AS first_approval,
    max(approved_at) AS last_approval
FROM approvals
GROUP BY approver
ORDER BY approved DESC, approver
LIMIT 1000;
