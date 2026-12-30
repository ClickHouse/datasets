#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

T="\`$DB\`.hackerone_reports"
assert_min_rows hackerone_reports 15000
assert_unique hackerone_reports id
assert_query "every report has a program and a title" "SELECT countIf(program = '' OR title = '') = 0 FROM $T"
assert_query "the first commit's reports are there: over 6,000 first seen on 2019-04-19, none before" "
    SELECT min(first_seen) = '2019-04-19' AND countIf(first_seen = '2019-04-19') > 6000 FROM $T"
# The longest pause so far was seven months, in 2021.
assert_query "the newest report was first seen less than eight months ago" "
    SELECT max(first_seen) >= today() - INTERVAL 8 MONTH FROM $T"
assert_query "at least 80% of the reports have a weakness" "SELECT countIf(weakness != '') >= 0.8 * count() FROM $T"
assert_query "over 3,000 reports have a bounty, none negative or above a million" "
    SELECT countIf(bounty > 0) > 3000 AND min(bounty) >= 0 AND max(bounty) < 1000000 FROM $T"
monitor_finish
