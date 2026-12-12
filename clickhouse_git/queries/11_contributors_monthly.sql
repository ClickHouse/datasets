-- Contributors per month. The number of distinct commit authors in every month.
--
-- Bots and AI agents are left out: `robot-clickhouse`, `dependabot[bot]`, `Cursor Agent`,
-- `Groene AI` and the like, matched by name. A person who committed under two spellings of their
-- name is counted twice.
SELECT toStartOfMonth(time) AS month, uniqExact(author) AS contributors, count() AS commits
FROM clickhouse_commits
WHERE time >= '2008-01-01'
  AND NOT match(author, '(?i)\\[bot\\]|\\bbot\\b|robot|\\s(AI|Agent)$|^Claude$')
GROUP BY month
ORDER BY month
FORMAT Chart
SETTINGS chart_y = 'contributors';
