-- How people respond to pings, review requests and being assigned by someone else. In
-- ClickHouse/ClickHouse: how often they act on that issue or pull request within a week, and the
-- median time until they do.
--
-- Acting means any event of theirs on the same thread afterwards: a comment, a review, a line comment,
-- a reaction, a commit, a label, closing or merging. A mention by the person themselves (they act within
-- seconds of it) and self-assignment do not count; nor does the last week, which has not had its week
-- yet. A request to a team, rather than a person, has no login and is left out.
WITH requests AS
(
    SELECT DISTINCT
        number,
        multiIf(type = 'mentioned', 'ping', type = 'review_requested', 'review', 'assign') AS kind,
        if(type = 'mentioned', actor, target) AS person,
        time
    FROM clickhouse_github_events
    WHERE repo = 'ClickHouse/ClickHouse'
        AND (type = 'mentioned' OR (type IN ('review_requested', 'assigned') AND actor != target))
        AND person != '' AND time < now() - INTERVAL 7 DAY
),
actions AS
(
    SELECT number, actor AS person, time
    FROM clickhouse_github_events
    WHERE repo = 'ClickHouse/ClickHouse'
        AND type IN ('commented', 'reviewed', 'review_commented', 'reacted', 'committed', 'head_ref_force_pushed',
                     'labeled', 'unlabeled', 'closed', 'reopened', 'merged', 'renamed_title', 'ready_for_review',
                     'convert_to_draft', 'added_to_merge_queue', 'edited')
),
responses AS
(
    SELECT q.kind, q.person, dateDiff('second', q.time, a.time) AS delay
    FROM requests AS q
    ASOF LEFT JOIN actions AS a ON q.number = a.number AND q.person = a.person AND a.time >= q.time
    -- an action within seconds of the mention is the person mentioning themselves
    WHERE a.person = '' OR a.time > q.time + INTERVAL 10 SECOND
)
SELECT
    person,
    countIf(kind = 'ping') AS pings,
    round(100 * countIf(kind = 'ping' AND a_week) / pings) AS pings_answered_pct,
    round(medianIf(delay, kind = 'ping' AND a_week) / 3600, 1) AS ping_median_hours,
    countIf(kind = 'review') AS review_requests,
    round(100 * countIf(kind = 'review' AND a_week) / review_requests) AS reviews_answered_pct,
    round(medianIf(delay, kind = 'review' AND a_week) / 3600, 1) AS review_median_hours,
    countIf(kind = 'assign') AS assignments,
    round(100 * countIf(kind = 'assign' AND a_week) / assignments) AS assignments_answered_pct,
    round(medianIf(delay, kind = 'assign' AND a_week) / 3600, 1) AS assignment_median_hours
FROM (SELECT *, delay > 0 AND delay <= 7 * 86400 AS a_week FROM responses)
GROUP BY person
HAVING pings + review_requests + assignments >= 100
ORDER BY pings + review_requests + assignments DESC
LIMIT 1000;
