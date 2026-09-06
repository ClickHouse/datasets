#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows mediawiki_history 1000000
assert_min_rows mediawiki_history_files 1
# Snapshots are monthly and only the last two stay online; more than three months behind means the
# rebuild has been failing long enough that the snapshot it was built from is gone.
assert_query "the loaded snapshot is at most 3 months old" "
    SELECT parseDateTimeBestEffortOrZero(max(snapshot) || '-01') >= toStartOfMonth(now() - INTERVAL 3 MONTH)
    FROM \`$DB\`.mediawiki_history_files"
assert_query "every event has a wiki and a timestamp" "
    SELECT count() = 0 FROM \`$DB\`.mediawiki_history WHERE wiki_db = '' OR event_timestamp = 0"
assert_query "the events and the file list agree on the row count" "
    SELECT (SELECT sum(rows) FROM \`$DB\`.mediawiki_history_files) = (SELECT count() FROM \`$DB\`.mediawiki_history)"
assert_query "only one snapshot is loaded" "SELECT uniqExact(snapshot) = 1 FROM \`$DB\`.mediawiki_history_files"
monitor_finish
