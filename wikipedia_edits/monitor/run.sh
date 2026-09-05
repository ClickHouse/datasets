#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_fresh wikipedia_edits time '10 MINUTE'
assert_query "at least 5 events per second on average over the last hour" "SELECT count() > 5 * 3600 FROM \`$DB\`.wikipedia_edits WHERE time >= now() - INTERVAL 1 HOUR"
monitor_finish
