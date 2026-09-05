#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_fresh aws_spot_prices time '2 HOUR'
assert_query "at least 25 regions in the last day" "SELECT uniqExact(region) >= 25 FROM \`$DB\`.aws_spot_prices WHERE time >= now() - INTERVAL 1 DAY"
monitor_finish
