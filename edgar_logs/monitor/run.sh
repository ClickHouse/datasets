#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows edgar_logs 1000000000
# Measured as a fraction of the window rather than as a maximum gap: two days went missing from a
# 91-day load because a transfer failed, and no threshold on gap length would have noticed two isolated
# days. Subtracting two Dates gives days as a number, so the old `gap > 4 DAY` was a syntax error and
# the check had never run at all.
assert_query "the loaded window has almost no missing days" "
    SELECT uniqExact(toDate(time)) / (dateDiff('day', min(toDate(time)), max(toDate(time))) + 1) > 0.99
    FROM \`$DB\`.edgar_logs"
assert_query "the anonymised IPs all end in three letters" "
    SELECT countIf(NOT match(ip, '^[0-9]{1,3}\\\\.[0-9]{1,3}\\\\.[0-9]{1,3}\\\\.[a-z]{3}\$')) / count() < 0.001
    FROM \`$DB\`.edgar_logs"
assert_query "most requests succeeded" "
    SELECT countIf(code = 200) / count() > 0.5 FROM \`$DB\`.edgar_logs"
assert_query "every request names a filer" "
    SELECT countIf(cik = 0) / count() < 0.01 FROM \`$DB\`.edgar_logs"
monitor_finish
