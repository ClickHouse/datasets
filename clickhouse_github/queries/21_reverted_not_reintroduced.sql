-- The latest reverted pull requests that were not reintroduced. In ClickHouse/ClickHouse: a merged
-- `Revert "..."` pull request, the one it reverted, and nothing merged since that brings it back.
--
-- The reverted pull request is the one named in the `Reverts ClickHouse/ClickHouse#N` line GitHub's
-- revert button writes, or else the last one merged under the same title. It counts as reintroduced
-- when a later merged pull request reverts the revert (`Revert "Revert ..."`, by title or by its
-- `Reverts` line), or has the original title again - also with something appended, like
-- "(attempt 2)", when the title is long enough not to be a common phrase. Reverts of backports to
-- release branches are left out; the revert in master is listed on its own.
WITH
merged AS
(
    SELECT number, title, author, merged_at,
           toUInt32OrZero(extract(body, '^Reverts ClickHouse/ClickHouse#(\d+)')) AS reverts
    FROM clickhouse_github_issues FINAL
    WHERE repo = 'ClickHouse/ClickHouse' AND type = 'PullRequest' AND state = 'MERGED'
),
reverts AS
(
    SELECT
        r.number AS revert,
        r.merged_at AS reverted_at,
        r.author AS reverted_by,
        r.title AS revert_title,
        extract(r.title, '^Revert "(.*)"$') AS original_title,
        if(r.reverts != 0, r.reverts, t.number) AS original
    FROM merged AS r
    LEFT JOIN
    (
        SELECT title, argMax(number, merged_at) AS number FROM merged GROUP BY title
    ) AS t ON t.title = extract(r.title, '^Revert "(.*)"$')
    WHERE startsWith(r.title, 'Revert "') AND NOT startsWith(r.title, 'Revert "Revert') AND original_title != ''
        AND NOT match(original_title, '^(Backport|Cherry pick) #')
),
reintroduced AS
(
    SELECT DISTINCT q.revert
    FROM reverts AS q CROSS JOIN merged AS m
    WHERE m.merged_at > q.reverted_at
        AND (m.reverts = q.revert
             OR m.title = concat('Revert "', q.revert_title, '"')
             OR m.title = q.original_title
             OR (length(q.original_title) >= 25 AND startsWith(m.title, q.original_title)))
)
SELECT
    q.reverted_at,
    q.revert,
    q.reverted_by,
    q.original,
    o.author AS original_author,
    q.original_title,
    o.merged_at AS original_merged_at,
    dateDiff('day', o.merged_at, q.reverted_at) AS days_in_master
FROM reverts AS q
LEFT JOIN merged AS o ON o.number = q.original
WHERE q.revert NOT IN (SELECT revert FROM reintroduced)
ORDER BY q.reverted_at DESC
LIMIT 1000;
