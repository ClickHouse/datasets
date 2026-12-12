-- Every revision of the description of an issue: who changed it, when, and how much. `body` is
-- the text after the edit and `previous_body` the text before, so any diff tool can show the
-- change; GitHub's own "edited" dropdown shows the same list.
WITH 'ClickHouse/ClickHouse' AS r, 136082 AS n
SELECT time, actor, length(previous_body) AS before, length(body) AS after,
       substring(body, 1, 100) AS starts
FROM clickhouse_github_events FINAL
WHERE repo = r AND number = n AND type = 'edited' AND subject_type = 'Issue'
ORDER BY time;
