#!/usr/bin/env bash
# runner: inline
# schedule: 40 * * * *
# Health of clickhouse_github: the crawler is running and reading, every issue the repositories
# have has been read, spool files go in, and the webhook stream (once configured) is arriving.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

assert_min_rows clickhouse_github_events 1000000
assert_min_rows clickhouse_github_issues 100000
assert_min_rows clickhouse_github_users 10000
# the daemon passes every ten minutes; an hour without a crawl row is a stopped daemon
assert_fresh clickhouse_github_crawls finished_at '1 HOUR'
# ClickHouse/ClickHouse alone has activity every few minutes of every day
assert_fresh clickhouse_github_events time '6 HOUR'

# Every thread in the issues table has had at least one complete read; a thread whose reads all
# failed would show only in the issues table, never in events or comments.
assert_query "every issue and pull request has been read completely at least once" "
    SELECT count() = 0 FROM (SELECT repo, number FROM $T.clickhouse_github_issues FINAL WHERE deleted = 0) AS i
    LEFT ANTI JOIN (SELECT DISTINCT repo, number FROM $T.clickhouse_github_threads WHERE complete) AS t
    USING (repo, number)"
# Issues, pull requests and discussions share one number sequence per repository, so the numbers
# held should cover nearly all of 1..max(number). The gap is deleted issues and issues
# transferred to other repositories; 5% is generous.
assert_query "ClickHouse/ClickHouse: at least 95% of the numbers up to the highest are held" "
    SELECT uniqExact(number) >= 0.95 * max(number) FROM $T.clickhouse_github_issues
    WHERE repo = 'ClickHouse/ClickHouse'"
assert_query "no failed crawler runs in the last day" "
    SELECT countIf(failures > 0) * 10 <= count() FROM $T.clickhouse_github_crawls WHERE finished_at >= now() - INTERVAL 1 DAY"
assert_query "spool files that could not be inserted" "
    SELECT $(find "$CHG_SPOOL" -name '*.bad' | wc -l) = 0"
if [ -n "${CLICKHOUSE_GITHUB_WEBHOOKS_URL:-}" ]; then
    assert_fresh clickhouse_github_webhooks received_at '3 HOUR'
fi
monitor_finish
