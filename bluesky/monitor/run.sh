#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_fresh bluesky time '10 MINUTE'
assert_query "at least 500 events per second on average over the last hour" "SELECT count() > 500 * 3600 FROM \`$DB\`.bluesky WHERE time >= now() - INTERVAL 1 HOUR"
monitor_finish
