-- Open pull requests referenced by the most other pull requests and issues. Across the organization:
-- how many pull requests and how many issues link to each one, from how many people, and the last
-- time it happened.
--
-- A pull request or issue that mentions the same one several times counts once, in its description or
-- in any of its comments, and also if it is in a repository outside the organization. Links from
-- commit messages are not counted. References made by bots and AI agents count, but `people` leaves
-- these accounts out. Numbers below 100 are left out, because GitHub links any "#1" or
-- "#2" written in text, so the first pull requests of every repository collect references by accident.
SELECT
    e.references AS references,
    e.from_pull_requests AS from_pull_requests,
    e.from_issues AS from_issues,
    e.people AS people,
    i.repo AS repo,
    i.number AS number,
    i.title AS title,
    i.author AS author,
    i.is_draft AS is_draft,
    i.created_at AS created_at,
    e.last_reference AS last_reference
FROM
(
    SELECT
        repo,
        number,
        uniqExact(ref) AS references,
        uniqExactIf(ref, data.source.__typename::String = 'PullRequest') AS from_pull_requests,
        uniqExactIf(ref, data.source.__typename::String = 'Issue') AS from_issues,
        uniqExactIf(actor, actor NOT IN (SELECT login FROM clickhouse_github_users WHERE type = 'Bot')
            AND actor != '' AND NOT startsWith(actor, 'robot-')
            AND actor NOT IN ('groeneai', 'snelheidai', 'oranjeai', 'clickgapai', 'polyglotAI-bot', 'nerveai',
                              'neuroalexey', 'loomsai', 'connectorsec', 'codecov-commenter', 'golangcibot')) AS people,
        max(time) AS last_reference
    FROM clickhouse_github_events FINAL
    WHERE type = 'cross_referenced' AND number >= 100
        AND (repo, number) IN
        (
            SELECT repo, number FROM clickhouse_github_issues FINAL
            WHERE type = 'PullRequest' AND state = 'OPEN' AND NOT deleted
        )
    GROUP BY repo, number
) AS e
INNER JOIN
(
    SELECT repo, number, title, author, is_draft, created_at FROM clickhouse_github_issues FINAL
    WHERE type = 'PullRequest' AND state = 'OPEN' AND NOT deleted
) AS i USING (repo, number)
ORDER BY references DESC, last_reference DESC
LIMIT 1000;
