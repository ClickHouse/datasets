#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows rpki_roas 500000000
assert_min_rows rpki_files 300

assert_query "the table holds what the ledger says was inserted" "
    SELECT (SELECT count() FROM \`$DB\`.rpki_roas)
         = (SELECT sum(rows_loaded) FROM \`$DB\`.rpki_files FINAL)"
assert_query "every day in the ledger is a day in the table" "
    SELECT (SELECT uniqExact((tal, snapshot_date)) FROM \`$DB\`.rpki_roas)
        <= (SELECT sum(length(days)) FROM \`$DB\`.rpki_files FINAL)"
assert_query "a TAL-month appears once in the ledger" "
    SELECT count() = uniqExact((tal, month)) FROM \`$DB\`.rpki_files FINAL"
assert_query "no day is claimed twice within a month" "
    SELECT countIf(length(days) != length(arrayDistinct(days))) = 0 FROM \`$DB\`.rpki_files FINAL"

# A ROA object is one row per day. Duplicates would mean a day loaded twice, which is what the
# days array exists to prevent. Checked on the newest day: uniqExact over the whole table needs
# more memory than a health check is allowed.
assert_query "a ROA object appears once per day" "
    SELECT count() = uniqExact((uri, asn, prefix)) FROM \`$DB\`.rpki_roas
    WHERE snapshot_date = (SELECT max(snapshot_date) FROM \`$DB\`.rpki_roas) AND tal = 'ripencc'"

assert_query "the five current trust anchors are all present today" "
    SELECT uniqExact(tal) = 5 FROM \`$DB\`.rpki_roas
    WHERE snapshot_date = (SELECT max(snapshot_date) FROM \`$DB\`.rpki_roas)
      AND tal IN ('afrinic','apnic','arin','lacnic','ripencc')"
assert_query "prefix lengths are legal in their own family" "
    SELECT countIf(isIPv4String(splitByChar('/', prefix)[1]) AND prefix_length > 32) = 0
       AND countIf(prefix_length = 0 OR prefix_length > 128) = 0
    FROM \`$DB\`.rpki_roas"
assert_query "max_length is never shorter than the prefix" "
    SELECT countIf(max_length < prefix_length) = 0 FROM \`$DB\`.rpki_roas"
assert_query "the prefix column and the parsed address agree" "
    SELECT countIf(prefix != splitByChar('/', prefix)[1] || '/' || toString(prefix_length)) = 0
    FROM \`$DB\`.rpki_roas WHERE snapshot_date = (SELECT max(snapshot_date) FROM \`$DB\`.rpki_roas)"
# AS0 ROAs are real - "this prefix must not be originated by anyone" - so zero is a value here and
# not a parse failure. What would be a parse failure is *most* of them being zero.
assert_query "AS0 ROAs are a small minority" "
    SELECT countIf(asn = 0) / count() < 0.02 FROM \`$DB\`.rpki_roas"
assert_query "certificate validity windows are the right way round" "
    SELECT countIf(not_after <= not_before) = 0 FROM \`$DB\`.rpki_roas
    WHERE not_before IS NOT NULL AND not_after IS NOT NULL"
assert_query "snapshots start when roas.csv does and end today" "
    SELECT min(snapshot_date) >= toDate('2015-01-01') AND max(snapshot_date) <= today()
    FROM \`$DB\`.rpki_roas"
# RPKI adoption only goes one way at this timescale. A year-on-year fall would mean days missing.
assert_query "the signed space keeps growing year on year" "
    SELECT countIf(n < prev) = 0 FROM (
        SELECT toYear(snapshot_date) AS y, max(n) AS n, any(0) AS ignore,
               lagInFrame(max(n)) OVER (ORDER BY toYear(snapshot_date)) AS prev
        FROM (SELECT snapshot_date, count() AS n FROM \`$DB\`.rpki_roas
              WHERE tal IN ('afrinic','apnic','arin','lacnic','ripencc') GROUP BY snapshot_date)
        GROUP BY y ORDER BY y)"
assert_fresh rpki_roas snapshot_date '4 DAY'
monitor_finish
