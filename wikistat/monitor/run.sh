#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_fresh wikistat time '5 HOUR'
assert_no_gaps wikistat time HOUR "$(sql_scalar "toStartOfHour(now() - INTERVAL 30 DAY)")"
assert_query "recent hours have plausible volume (> 1 M rows/hour)" "SELECT min(c) > 1000000 FROM (SELECT toStartOfHour(time) AS h, count() AS c FROM \`$DB\`.wikistat WHERE time >= now() - INTERVAL 2 DAY AND time < now() - INTERVAL 4 HOUR GROUP BY h)"
monitor_finish
