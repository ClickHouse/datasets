-- The most referenced issues and pull requests: how many times other issues, pull requests and
-- commits linked to each one. The top is CI: one "Hung check failed" or flaky-test issue that every
-- failing run points at. Numbers below 100 are left out, because GitHub links any "#1" or "#2"
-- written in text, so the first issues of every repository collect references by accident.
SELECT
    repo,
    number,
    count() AS references,
    any(i.type) AS type,
    any(i.title) AS title,
    any(i.state) AS state,
    any(i.comments) AS comments,
    any(i.created_at) AS created_at,
    any(i.closed_at) AS closed_at
FROM clickhouse_github_events AS e FINAL
JOIN clickhouse_github_issues AS i FINAL USING (repo, number)
WHERE e.type = 'cross_referenced' AND number >= 100
GROUP BY repo, number
ORDER BY references DESC
LIMIT 1000
