-- Pull requests removed from the merge queue, the newest first. In ClickHouse/ClickHouse, without being
-- merged: why (failed checks, a merge conflict, a timeout, or `manual` - by the person in `removed_by`),
-- and what became of the pull request since. `removed_by` is empty when the queue itself removed it.
SELECT
    e.time,
    e.number,
    i.title,
    i.author,
    e.data.reason::String AS reason,
    if(e.actor = 'github-merge-queue', '', e.actor) AS removed_by,
    i.state AS state_now
FROM clickhouse_github_events AS e FINAL
LEFT JOIN
(
    SELECT number, title, author, state FROM clickhouse_github_issues FINAL
    WHERE repo = 'ClickHouse/ClickHouse' AND type = 'PullRequest'
) AS i USING (number)
WHERE e.repo = 'ClickHouse/ClickHouse' AND e.type = 'removed_from_merge_queue'
    AND e.data.reason::String != 'merged'
ORDER BY e.time DESC
LIMIT 1000;
