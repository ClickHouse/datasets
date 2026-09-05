#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_fresh github_events file_time '4 HOUR'
assert_no_gaps github_events file_time HOUR "$(sql_scalar "toStartOfHour(now() - INTERVAL 30 DAY)")"
assert_query "recent hours have plausible volume (> 50 k events/hour)" "SELECT min(c) > 50000 FROM (SELECT file_time, count() AS c FROM \`$DB\`.github_events WHERE file_time >= now() - INTERVAL 2 DAY AND file_time < now() - INTERVAL 3 HOUR GROUP BY file_time)"
assert_min_rows github_events 7000000000
monitor_finish
