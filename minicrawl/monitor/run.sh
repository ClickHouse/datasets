#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_query "a crawl of at least 900 k pages finished in the last 2 days" "SELECT max(c) > 900000 FROM (SELECT date, count() AS c FROM \`$DB\`.minicrawl WHERE date >= today() - 2 GROUP BY date)"
assert_query "processed table matches the raw table for the latest day" "SELECT (SELECT count() FROM \`$DB\`.minicrawl WHERE date = (SELECT max(date) FROM \`$DB\`.minicrawl_processed)) = (SELECT count() FROM \`$DB\`.minicrawl_processed WHERE date = (SELECT max(date) FROM \`$DB\`.minicrawl_processed))"
assert_query "success rate above 60%" "SELECT avg(success) > 0.6 FROM \`$DB\`.minicrawl_processed WHERE date = (SELECT max(date) FROM \`$DB\`.minicrawl_processed)"
monitor_finish
