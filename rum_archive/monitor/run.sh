#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows rum_archive_page_loads 3000000
assert_min_rows rum_archive_days 2

# The ledger records BigQuery's own count for each partition before reading it. These agreeing is
# the whole correctness story for this dataset: it is what caught ReplacingMergeTree silently
# collapsing 3,386,590 rows into 88,569 because the sort key is not unique.
assert_query "every loaded day holds exactly the rows BigQuery reported" "
    SELECT countIf(rows_loaded != bq_rows) = 0 FROM \`$DB\`.rum_archive_days FINAL"
assert_query "the table holds the ledger's total, no more and no less" "
    SELECT (SELECT count() FROM \`$DB\`.rum_archive_page_loads)
         = (SELECT sum(rows_loaded) FROM \`$DB\`.rum_archive_days FINAL WHERE target = 'rum_archive_page_loads')"
assert_query "a day is loaded once" "
    SELECT count() = uniqExact((feed, day)) FROM \`$DB\`.rum_archive_days FINAL"

assert_query "beacons are counts, never negative" "
    SELECT min(beacons) >= 0 FROM \`$DB\`.rum_archive_page_loads"
assert_query "dates are inside the archive's published range" "
    SELECT min(date) >= toDate('2021-10-01') AND max(date) <= today() FROM \`$DB\`.rum_archive_page_loads"
# A row is a bucket, not a page load, so beacons should mostly be > 1; if it were ever all 1s the
# aggregation would have broken upstream and the table would be 200 million rows a day.
assert_query "rows are aggregated buckets rather than individual page loads" "
    SELECT avg(beacons) > 1 FROM \`$DB\`.rum_archive_page_loads"
# Nullable, not zero: a feed that does not publish a metric must be distinguishable from one that
# published it and saw nothing. The Akamai feed has no INP sub-phase columns at all.
assert_query "a metric a feed does not publish is NULL, not zero" "
    SELECT countIf(inpinputdelayavg = 0) = 0 FROM \`$DB\`.rum_archive_page_loads WHERE feed = 'akamai'"
assert_query "core web vitals are present for the main feed" "
    SELECT countIf(lcpavg IS NOT NULL) > 0 AND countIf(clsavg IS NOT NULL) > 0
    FROM \`$DB\`.rum_archive_page_loads WHERE feed = 'akamai'"
monitor_finish
