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
# Almost at most once. 57 serials of the 33,549 that ever fail are marked failed on more than
# one date - a drive pulled, tested, put back and failed again, or a serial Backblaze has seen
# on two drives. 0.17%, and it is in the published data rather than something a load can cause.
assert_query "a drive fails at most once" "
    SELECT count() / (SELECT uniqExact(serial_number) FROM \`$DB\`.backblaze_drive_stats FINAL
                      WHERE failure = 1) < 0.005
    FROM (
        SELECT serial_number, uniqExact(date) AS days_failed
        FROM \`$DB\`.backblaze_drive_stats FINAL WHERE failure = 1
        GROUP BY serial_number HAVING days_failed > 1)"
assert_query "failures are rare" "
    SELECT sum(failure) / count() < 0.001 FROM \`$DB\`.backblaze_drive_stats"
# Seven rows of 744,079,281 name neither, which is the source's own noise over thirteen years.
assert_query "every row names a model and a serial" "
    SELECT countIf(model = '' OR serial_number = '') / count() < 0.000001
    FROM \`$DB\`.backblaze_drive_stats"
assert_query "capacities are plausible or flagged" "
    SELECT countIf(capacity_bytes > 0 AND capacity_bytes < 100000000) = 0
    FROM \`$DB\`.backblaze_drive_stats"
# Power-on hours should only climb for a given drive, and a wholesale breakage - the column read
# from the wrong position - would make most rows fail this. A handful do fail it for real: 155 of
# 9.5 M in the 2013 data, including a batch of Western Digital drives that all lost exactly 1,069
# hours on 2013-06-17, and drives whose counter simply resets. So this is a rate, not a count.
#
# Three models, not all 744 million rows. A window function sorts its input whatever the table's
# own order is, so this died with "Query memory limit exceeded: would use 7.45 GiB" and the
# spill at 3 GB did not save it; `optimize_read_in_order` does not reach a window. Model leads
# the sort key, so naming three of them prunes to their granules: 205,906,841 rows, which is
# 28% of the table and runs. They are the three largest fleets and span 4 TB to 16 TB and
# Seagate to Toshiba, which is enough for what this is actually for - a column read from the
# wrong position would fail most rows of any model. Measured 2026-11-15: 701 backward steps in
# 205,906,841 rows, a rate of 3.4e-6 against a bound of 1e-4.
assert_query "power-on hours climb, apart from known counter resets" "
    SELECT countIf(prev > smart_9_raw + 1) / count() < 0.0001 FROM (
        SELECT smart_9_raw,
               any(smart_9_raw) OVER (PARTITION BY model, serial_number ORDER BY date
                                      ROWS BETWEEN 1 PRECEDING AND 1 PRECEDING) AS prev
        FROM \`$DB\`.backblaze_drive_stats FINAL
        WHERE model IN ('ST4000DM000', 'TOSHIBA MG07ACA14TA', 'ST16000NM001G')
          AND smart_9_raw IS NOT NULL
        SETTINGS max_bytes_before_external_sort = 3000000000)"
# The ledger counts rows inserted, the table counts rows kept, and backblaze_drive_stats is a
# ReplacingMergeTree on (model, serial_number, date): reloading a quarter - which is how Q1
# 2018 was repaired after the spreadsheet-mangled day stopped it - supersedes the rows that
# were already there and the two numbers part company by exactly the overlap. 39,396 of
# 744,118,677 on 2026-11-15.
assert_query "the ledger agrees with the table" "
    WITH (SELECT sum(rows) FROM \`$DB\`.backblaze_files FINAL) AS ledger,
         (SELECT count() FROM \`$DB\`.backblaze_drive_stats FINAL) AS tbl
    SELECT tbl <= ledger AND (ledger - tbl) / ledger < 0.001"
monitor_finish
