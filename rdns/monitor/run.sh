#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows rdns 1000000000
assert_query "the latest complete scan is less than 400 days old" "SELECT max(time) >= now() - INTERVAL 400 DAY FROM (SELECT time FROM \`$DB\`.rdns GROUP BY time HAVING count() > 3000000000)"
assert_query "plausible share of IPs with PTR records (20-60%)" "SELECT avg(status = 0 AND domain != '') BETWEEN 0.2 AND 0.6 FROM \`$DB\`.rdns WHERE time = (SELECT max(time) FROM \`$DB\`.rdns)"
monitor_finish
