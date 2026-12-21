-- Open pull requests with the most reactions. Across the organization, the reactions on the pull
-- request itself (not on its comments), spelled out as emoji.
SELECT
    arraySum(mapValues(reactions)) AS total,
    arrayStringConcat(arrayMap((k, v) -> concat(
        transform(k, ['THUMBS_UP', 'THUMBS_DOWN', 'LAUGH', 'HOORAY', 'CONFUSED', 'HEART', 'ROCKET', 'EYES'],
                     ['👍', '👎', '😄', '🎉', '😕', '❤️', '🚀', '👀'], k), ' ', toString(v)),
        mapKeys(reactions), mapValues(reactions)), '  ') AS breakdown,
    repo,
    number,
    title,
    author,
    is_draft,
    created_at,
    updated_at,
    comments
FROM clickhouse_github_issues FINAL
WHERE type = 'PullRequest' AND state = 'OPEN' AND total > 0
ORDER BY total DESC, updated_at DESC
LIMIT 1000;
