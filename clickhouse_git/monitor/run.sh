#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_fresh clickhouse_commits time '3 DAY'
assert_fresh clickhouse_files time '2 DAY'
assert_min_rows clickhouse_commits 150000   # 172 k after the skip-paths and merge-commit filters
assert_min_rows clickhouse_line_changes 7000000
assert_query "file_changes and commits agree" "SELECT (SELECT uniqExact(commit_hash) FROM \`$DB\`.clickhouse_file_changes) BETWEEN 0.95 * (SELECT count() FROM \`$DB\`.clickhouse_commits) AND (SELECT count() FROM \`$DB\`.clickhouse_commits)"

# No snapshot may contain a file that did not exist yet. A file that turns up on one day, was never
# there before, and is not seen again for a month did not exist on that day - the snapshot is of
# some other day. That is how a tree from June 2026 was found filed under 2025-08-27: `git rev-list
# --before` picks by timestamp across every commit reachable from master, branch commits included,
# and one of ClickHouse's own commits carries a date ten months before its content.
assert_query "no snapshot holds files from the future" "
    SELECT count() = 0 FROM (
        SELECT day, count() AS n FROM (
            SELECT arrayFilter((x, i) -> (i = 1) AND (length(ds) > 1) AND (ds[2] > x + 30), ds, arrayEnumerate(ds)) AS impossible
            FROM (SELECT path, arraySort(groupArray(toUInt32(toDate(time)))) AS ds
                  FROM \`$DB\`.clickhouse_files GROUP BY path)
        ) ARRAY JOIN impossible AS day
        GROUP BY day HAVING n > 100)"

# The repository grows and shrinks, but not by a quarter in a day and back again the next.
assert_query "no snapshot is wildly out of line with its neighbours" "
    SELECT count() = 0 FROM (
        SELECT files, lagInFrame(files) OVER (ORDER BY time ROWS BETWEEN 1 PRECEDING AND 1 FOLLOWING) AS prev,
               leadInFrame(files) OVER (ORDER BY time ROWS BETWEEN 1 PRECEDING AND 1 FOLLOWING) AS next
        FROM (SELECT time, count() AS files FROM \`$DB\`.clickhouse_files GROUP BY time)
    ) WHERE prev > 1000 AND next > 1000 AND files > 1.2 * greatest(prev, next)"

# Pull request tables (clickhouse_git/prs, every minute). Current: an open pull request the crawl
# has had for half an hour is in them with the head the crawl has. Not all: one with an empty diff
# and no commits has no rows.
assert_query "pull request tables follow clickhouse_github_issues" "
    SELECT countIf((number, head_sha) IN (SELECT number, head_sha FROM \`$DB\`.clickhouse_pr_file_changes
                                          UNION DISTINCT SELECT number, head_sha FROM \`$DB\`.clickhouse_pr_commits))
           >= 0.97 * count()
    FROM \`$DB\`.clickhouse_github_issues FINAL
    WHERE repo = 'ClickHouse/ClickHouse' AND type = 'PullRequest' AND state = 'OPEN' AND NOT deleted
      AND updated_at < now() - INTERVAL 30 MINUTE"
assert_min_rows clickhouse_pr_file_changes 1500000      # 1.75 M after the backfill of 2026-12-20
assert_min_rows clickhouse_pr_line_changes 95000000      # 108.9 M
assert_min_rows clickhouse_pr_commits 850000            # 964 k
# The diff is the one GitHub shows: its own totals must agree for nearly every open pull request.
# They differ where GitHub has not recomputed after a push, or rename detection gave up differently.
assert_query "pull request diffs agree with GitHub's totals" "
    SELECT countIf(g.additions = d.added AND g.deletions = d.deleted) >= 0.9 * count()
    FROM (SELECT number, sum(lines_added) AS added, sum(lines_deleted) AS deleted, any(head_sha) AS head
          FROM \`$DB\`.clickhouse_pr_file_changes GROUP BY number) AS d
    INNER JOIN (SELECT number, additions, deletions, head_sha FROM \`$DB\`.clickhouse_github_issues FINAL
                WHERE repo = 'ClickHouse/ClickHouse' AND type = 'PullRequest' AND state = 'OPEN') AS g
        ON g.number = d.number AND g.head_sha = d.head"
# No diff wildly larger than GitHub's: a wrong base - a stale or moved branch tip - turns a
# ten-file pull request into seventy thousand files, and nothing else catches that.
assert_query "no pull request diff is far larger than GitHub's" "
    SELECT count() <= 10 FROM (SELECT number, count() AS files FROM \`$DB\`.clickhouse_pr_file_changes GROUP BY number) AS d
    INNER JOIN (SELECT number, changed_files FROM \`$DB\`.clickhouse_github_issues FINAL
                WHERE repo = 'ClickHouse/ClickHouse' AND type = 'PullRequest' AND changed_files > 0) AS g USING (number)
    WHERE d.files > 10 * g.changed_files + 100"
# The lines are the same diff as the files: their counts add up, per pull request and head.
assert_query "pull request lines add up to their files" "
    SELECT countIf(l.added = f.added AND l.deleted = f.deleted) >= 0.999 * count()
    FROM (SELECT number, head_sha, sum(lines_added) AS added, sum(lines_deleted) AS deleted
          FROM \`$DB\`.clickhouse_pr_file_changes GROUP BY ALL HAVING added + deleted > 0) AS f
    LEFT JOIN (SELECT number, head_sha, countIf(sign = 1) AS added, countIf(sign = -1) AS deleted
               FROM \`$DB\`.clickhouse_pr_line_changes GROUP BY ALL) AS l USING (number, head_sha)"

monitor_finish
