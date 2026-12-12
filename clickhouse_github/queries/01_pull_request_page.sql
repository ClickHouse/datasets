-- The page of one pull request, as GitHub draws it: the header (title, state, author, branches,
-- labels), then the conversation in order - the description as first written, comments, reviews
-- with their verdict, commits, labels added and removed, review requests, dismissals, the merge.
-- Change the repository and number to see any other issue or pull request.
WITH 'ClickHouse/ClickHouse' AS r, 133777 AS n
SELECT
    formatDateTime(time, '%F %T') AS at,
    actor,
    type,
    multiIf(
        type IN ('labeled', 'unlabeled'), label,
        type IN ('assigned', 'unassigned', 'review_requested', 'review_request_removed'), target,
        type = 'renamed_title', concat(previous_title, ' -> ', title),
        type = 'committed', concat(substring(commit_id, 1, 8), ' ', splitByChar('\n', body)[1]),
        type = 'reviewed', concat(state, if(body = '', '', ': '), substring(body, 1, 120)),
        type = 'review_dismissed', concat('was ', state, ': ', body),
        type IN ('cross_referenced', 'referenced', 'connected', 'marked_as_duplicate'), ref,
        substring(replaceAll(body, '\n', ' '), 1, 150)) AS what
FROM clickhouse_github_events FINAL
WHERE repo = r AND number = n
  -- edits and reactions are shown on the item they belong to, not in the conversation
  AND type NOT IN ('edited', 'reacted', 'subscribed', 'unsubscribed', 'mentioned')
ORDER BY time, event_id;
