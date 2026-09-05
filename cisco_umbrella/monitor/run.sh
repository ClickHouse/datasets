#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_query "latest list is at most 3 days old" "SELECT max(date) >= today() - 3 FROM \`$DB\`.cisco_umbrella"
assert_query "every day of the last 60 days is present" "SELECT uniqExact(date) >= 58 FROM \`$DB\`.cisco_umbrella WHERE date >= today() - 60"
assert_query "lists have ~1 M entries" "SELECT min(c) > 900000 FROM (SELECT date, count() AS c FROM \`$DB\`.cisco_umbrella WHERE date >= today() - 30 AND rank > 0 GROUP BY date)"
monitor_finish
