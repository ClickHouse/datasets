-- The most reacted-to things across the organization, with the reactions as emoji, most frequent
-- first, and the number of people behind them. clickhouse_github_reactions has one row per
-- reaction, with who and when.
SELECT
    any(i.repo) AS repo,
    any(i.number) AS number,
    any(i.title) AS title,
    count() AS reactions,
    arrayStringConcat(arrayMap(k -> concat(
        transform(k.1, ['THUMBS_UP', 'THUMBS_DOWN', 'LAUGH', 'HOORAY', 'CONFUSED', 'HEART', 'ROCKET', 'EYES'],
                       ['👍', '👎', '😄', '🎉', '😕', '❤️', '🚀', '👀'], k.1), ' ', toString(k.2)),
        arraySort(k -> (-k.2, k.1), sumMap(map(x.content, 1))::Array(Tuple(String, UInt64)))), '  ') AS kinds,
    uniqExact(x.user) AS people
FROM clickhouse_github_reactions AS x FINAL
INNER JOIN clickhouse_github_issues AS i FINAL ON x.subject_id = i.id
WHERE x.removed = 0
GROUP BY x.subject_id
ORDER BY reactions DESC
LIMIT 1000;
