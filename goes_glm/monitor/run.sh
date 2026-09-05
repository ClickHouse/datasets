#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_fresh glm_lightning timestamp '3 HOUR'
assert_query "no empty hours in the last 7 days (there is always lightning somewhere in the Americas)" "SELECT uniqExact(toStartOfHour(timestamp)) >= 7 * 24 - 2 FROM \`$DB\`.glm_lightning WHERE timestamp >= now() - INTERVAL 7 DAY AND timestamp < now() - INTERVAL 2 HOUR"
monitor_finish
