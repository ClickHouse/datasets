#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_query "adsb.lol data is at most 4 days old" "SELECT max(date) >= today() - 4 FROM \`$DB\`.planes WHERE data_source = 'adsb.lol'"
assert_query "recent days have > 10 M positions" "SELECT min(c) > 10000000 FROM (SELECT date, count() AS c FROM \`$DB\`.planes WHERE data_source = 'adsb.lol' AND date >= today() - 10 AND date <= today() - 4 GROUP BY date)"
assert_query "samples are consistent with the full table (10% +- 1%)" "SELECT abs((SELECT count() FROM \`$DB\`.planes_sample10) / (SELECT count() FROM \`$DB\`.planes) - 0.1) < 0.01"
assert_min_rows planes 10000000000
monitor_finish
