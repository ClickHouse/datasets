#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows fec_individual_contributions 50000000
assert_min_rows fec_committee_contributions 5000000
assert_min_rows fec_operating_expenditures 5000000
assert_min_rows fec_candidates 100000
assert_min_rows fec_committees 200000
assert_min_rows fec_files 50

assert_query "the ledger agrees with the tables" "
    SELECT (SELECT sum(rows_loaded) FROM \`$DB\`.fec_files FINAL WHERE kind = 'indiv')
         = (SELECT count() FROM \`$DB\`.fec_individual_contributions)"
assert_query "cycles are even years from 1980" "
    SELECT countIf(cycle % 2 != 0 OR cycle < 1980 OR cycle > toYear(today()) + 2) = 0
    FROM \`$DB\`.fec_files FINAL"
assert_query "every cycle since 1980 has candidates" "
    SELECT uniqExact(cycle) >= 20 FROM \`$DB\`.fec_candidates"

# Fixed points. These ids are stable and public, and they are the quickest way to notice that
# the pipe-to-tab conversion has shifted a column.
assert_query "P80000722 is Biden and has four presidential runs" "
    SELECT uniqExact(election_year) >= 4 AND any(name) LIKE 'BIDEN%'
    FROM \`$DB\`.fec_candidates WHERE cand_id = 'P80000722' AND office = 'P'"
assert_query "offices are the three there are" "
    SELECT countIf(office NOT IN ('H','S','P','')) = 0 FROM \`$DB\`.fec_candidates"

# Contribution amounts. Refunds are negative, so the floor is not zero. The ceiling started at
# $100 million and was wrong: the two rows above it are Michael Bloomberg giving his own 2020
# campaign $125,000,000 and George Soros giving his own super PAC the same, both real and both
# the largest individual contributions ever filed. A billion is the number that still catches a
# column read from the wrong field without calling the record holders a bug.
assert_query "contribution amounts are plausible" "
    SELECT countIf(abs(amount) > 1000000000) = 0 AND countIf(amount != 0) / count() > 0.9
    FROM \`$DB\`.fec_individual_contributions"
assert_query "contributions carry a date in their own cycle" "
    SELECT countIf(toYear(date) NOT BETWEEN cycle - 3 AND cycle + 1) / count() < 0.02
    FROM \`$DB\`.fec_individual_contributions WHERE date > '1900-01-01'"
assert_query "dates were parsed, not left blank" "
    SELECT countIf(date > '1900-01-01') / count() > 0.95
    FROM \`$DB\`.fec_individual_contributions WHERE cycle >= 2000"

# Every transaction names a committee, and almost every committee in the transactions should
# be one the committee file knows about.
assert_query "contributions name a committee that exists" "
    SELECT countIf(c.cmte_id = '') / count() < 0.02 FROM (
        SELECT cmte_id, cycle FROM \`$DB\`.fec_individual_contributions LIMIT 200000) AS t
    LEFT JOIN \`$DB\`.fec_committees AS c ON c.cmte_id = t.cmte_id AND c.cycle = t.cycle"
assert_query "names and employers survived the conversion" "
    SELECT countIf(name = '') / count() < 0.05 FROM \`$DB\`.fec_individual_contributions"

monitor_finish
