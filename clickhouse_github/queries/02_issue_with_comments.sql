-- An issue as it is now: the header, then every comment in its current form with its reactions,
-- and which comments are hidden ("minimized") or deleted. Review comments of a pull request are
-- grouped into their conversations with clickhouse_github_review_threads.
SELECT
    created_at,
    author,
    text,
    arrayStringConcat(arrayMap((k, v) -> concat(
        transform(k, ['THUMBS_UP', 'THUMBS_DOWN', 'LAUGH', 'HOORAY', 'CONFUSED', 'HEART', 'ROCKET', 'EYES'],
                     ['👍', '👎', '😄', '🎉', '😕', '❤️', '🚀', '👀'], k), ' ', toString(v)),
        mapKeys(reactions), mapValues(reactions)), '  ') AS reactions,
    hidden
FROM
(
    SELECT 0 AS ord, created_at, author,
           concat('[', toString(type), ' ', state, '] ', title, ' ', toString(labels)) AS text,
           reactions, false AS hidden
    FROM clickhouse_github_issues FINAL WHERE repo = 'ClickHouse/ClickHouse' AND number = 126449
    UNION ALL
    SELECT 1, created_at, author, substring(body, 1, 300), reactions, is_minimized OR deleted = 1
    FROM clickhouse_github_comments FINAL WHERE repo = 'ClickHouse/ClickHouse' AND number = 126449
)
ORDER BY ord, created_at;
