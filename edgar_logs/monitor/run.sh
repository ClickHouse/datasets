#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows edgar_logs 1000000000
assert_query "the loaded window is contiguous" "
    WITH days AS (SELECT toDate(time) AS d FROM \`$DB\`.edgar_logs GROUP BY d)
    SELECT countIf(gap > 4 DAY) = 0 FROM (
        SELECT d - lagInFrame(d) OVER (ORDER BY d) AS gap FROM days ORDER BY d) WHERE gap > 0"
assert_query "the anonymised IPs all end in three letters" "
    SELECT countIf(NOT match(ip, '^[0-9]{1,3}\\\\.[0-9]{1,3}\\\\.[0-9]{1,3}\\\\.[a-z]{3}\$')) / count() < 0.001
    FROM \`$DB\`.edgar_logs"
assert_query "most requests succeeded" "
    SELECT countIf(code = 200) / count() > 0.5 FROM \`$DB\`.edgar_logs"
assert_query "every request names a filer" "
    SELECT countIf(cik = 0) / count() < 0.01 FROM \`$DB\`.edgar_logs"
monitor_finish
