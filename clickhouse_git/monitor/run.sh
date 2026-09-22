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

monitor_finish
