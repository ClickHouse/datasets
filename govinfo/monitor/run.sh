#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows govinfo_bills 100000
assert_min_rows govinfo_bill_actions 500000
assert_min_rows govinfo_bill_sponsors 1000000
assert_min_rows govinfo_bill_subjects 500000
assert_min_rows govinfo_bill_summaries 100000

assert_query "every bill type is present for the modern congresses" "
    SELECT uniqExact(bill_type) = 8 FROM \`$DB\`.govinfo_bills WHERE congress >= 113"
assert_query "the record starts at the 108th Congress" "
    SELECT min(congress) = 108 AND max(congress) >= 118 FROM \`$DB\`.govinfo_bills"
assert_query "a bill appears once" "
    SELECT count() = uniqExact((congress, bill_type, number)) FROM \`$DB\`.govinfo_bills"

# A congress runs two years and the House introduces several thousand bills in each; a count
# far outside that means a zip was truncated or a bill type was missed.
assert_query "a completed congress has a plausible number of House bills" "
    SELECT countIf(n < 3000 OR n > 20000) = 0 FROM (
        SELECT congress, count() AS n FROM \`$DB\`.govinfo_bills
        WHERE bill_type = 'hr' AND congress BETWEEN 108 AND 118 GROUP BY congress)"

# Every bill is introduced and referred somewhere, so it has at least one action and exactly
# one sponsor. A bill with none means the parse walked past the elements.
assert_query "bills have actions" "
    SELECT countIf(action_count = 0) / count() < 0.01 FROM \`$DB\`.govinfo_bills"
assert_query "bills have exactly one sponsor" "
    SELECT countIf(n != 1) / count() < 0.02 FROM (
        SELECT congress, bill_type, number, count() AS n FROM \`$DB\`.govinfo_bill_sponsors
        WHERE role = 'sponsor' GROUP BY congress, bill_type, number)"
assert_query "the child tables point at bills that exist" "
    SELECT countIf(b.number = 0) / count() < 0.001 FROM (
        SELECT congress, bill_type, number FROM \`$DB\`.govinfo_bill_actions LIMIT 100000) AS a
    LEFT JOIN \`$DB\`.govinfo_bills AS b
    ON b.congress = a.congress AND b.bill_type = a.bill_type AND b.number = a.number"

# Very few bills become law - about 3% - and that number being far off means became_law is
# reading the wrong element.
assert_query "a few per cent of bills become law" "
    SELECT countIf(became_law) / count() BETWEEN 0.005 AND 0.08
    FROM \`$DB\`.govinfo_bills WHERE congress BETWEEN 108 AND 117"
assert_query "dates are inside the congresses they belong to" "
    SELECT countIf(toYear(introduced_date) < 2003 OR introduced_date > today()) / count() < 0.001
    FROM \`$DB\`.govinfo_bills WHERE introduced_date > '1900-01-01'"

monitor_finish
