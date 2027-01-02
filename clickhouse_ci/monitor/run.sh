#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

T="\`$DB\`.clickhouse_ci_checks"
# A test starts up to a few hours before its job ends and the rows arrive.
assert_query "the newest row is less than six hours old" \
    "SELECT max(check_start_time) > now() - INTERVAL 6 HOUR FROM $T WHERE check_start_time > now() - INTERVAL 7 DAY"
# 30 to 300 million a day in 2026.
assert_query "over 5 million rows on each of the last seven full days" "
    SELECT count() = 7 AND min(c) > 5000000 FROM (
        SELECT toDate(check_start_time) AS d, count() AS c FROM $T
        WHERE check_start_time >= today() - 7 AND check_start_time < today() GROUP BY d)"
assert_query "only public repositories" "
    SELECT countIf(base_repo NOT IN ('ClickHouse/ClickHouse', 'ClickHouse/clickhouse-docs', 'kaynewu/ClickHouse', '')) = 0 FROM $T
    WHERE check_start_time >= today() - 7"
assert_query "master was tested in the last two days" "
    SELECT uniqExact(commit_sha) >= 3 FROM $T
    WHERE check_start_time >= now() - INTERVAL 2 DAY AND pull_request_number = 0 AND head_ref = 'master'"
if [ -n "$(state_get populated)" ]; then
    assert_min_rows clickhouse_ci_checks 40700000000
    assert_query "every month since November 2021" "
        SELECT uniqExact(partition_id) = dateDiff('month', toDate('2021-11-01'), today()) + 1 FROM system.parts
        WHERE database = '$DB' AND table = 'clickhouse_ci_checks' AND active AND partition_id >= '202111'"
fi
monitor_finish
