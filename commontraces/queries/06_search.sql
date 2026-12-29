-- Full-text search: the sessions that mention ClickHouse, and how often.
SELECT
    t.title,
    t.harness,
    t.model,
    m.messages,
    t.url
FROM
(
    SELECT trace_id, count() AS messages
    FROM commontraces_messages
    WHERE hasToken(content, 'ClickHouse')
    GROUP BY trace_id
) AS m
INNER JOIN commontraces AS t ON t.id = m.trace_id
ORDER BY m.messages DESC, t.id
LIMIT 1000;
