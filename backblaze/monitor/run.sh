#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows backblaze_drive_stats 5000000
assert_min_rows backblaze_files 1
assert_query "the record starts in 2013" "
    SELECT min(date) < toDate('2014-01-01') FROM \`$DB\`.backblaze_drive_stats"
assert_query "no day is in the future" "
    SELECT max(date) <= today() FROM \`$DB\`.backblaze_drive_stats"
# The whole dataset turns on this column meaning what it says, so check its shape rather than trust
# it: failure is a flag, and a drive fails at most once because the row is its last day in service.
assert_query "failure is 0 or 1" "
    SELECT countIf(failure > 1) = 0 FROM \`$DB\`.backblaze_drive_stats"
# Counted over distinct dates rather than summed, so that rows a merge has not yet collapsed do
# not read as a second failure.
assert_query "a drive fails at most once" "
    SELECT count() = 0 FROM (
        SELECT serial_number, uniqExact(date) AS days_failed
        FROM \`$DB\`.backblaze_drive_stats WHERE failure = 1
        GROUP BY serial_number HAVING days_failed > 1)"
assert_query "failures are rare" "
    SELECT sum(failure) / count() < 0.001 FROM \`$DB\`.backblaze_drive_stats"
assert_query "every row names a model and a serial" "
    SELECT countIf(model = '' OR serial_number = '') = 0 FROM \`$DB\`.backblaze_drive_stats"
assert_query "capacities are plausible or flagged" "
    SELECT countIf(capacity_bytes > 0 AND capacity_bytes < 100000000) = 0
    FROM \`$DB\`.backblaze_drive_stats"
# Power-on hours should only climb for a given drive, and a wholesale breakage - the column read
# from the wrong position - would make most rows fail this. A handful do fail it for real: 155 of
# 9.5 M in the 2013 data, including a batch of Western Digital drives that all lost exactly 1,069
# hours on 2013-06-17, and drives whose counter simply resets. So this is a rate, not a count.
assert_query "power-on hours climb, apart from known counter resets" "
    SELECT countIf(prev > smart_9_raw + 1) / count() < 0.0001 FROM (
        SELECT smart_9_raw,
               any(smart_9_raw) OVER (PARTITION BY serial_number ORDER BY date
                                      ROWS BETWEEN 1 PRECEDING AND 1 PRECEDING) AS prev
        FROM \`$DB\`.backblaze_drive_stats WHERE smart_9_raw IS NOT NULL
        SETTINGS max_bytes_before_external_sort = 3000000000)"
assert_query "the ledger agrees with the table" "
    SELECT (SELECT sum(rows) FROM \`$DB\`.backblaze_files FINAL) =
           (SELECT count() FROM \`$DB\`.backblaze_drive_stats FINAL)"
monitor_finish
