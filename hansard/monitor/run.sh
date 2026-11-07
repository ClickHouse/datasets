#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows hansard_speeches 1000000
assert_min_rows hansard_files 10000

assert_query "the table holds what the ledger counted" "
    SELECT (SELECT count() FROM \`$DB\`.hansard_speeches)
         = (SELECT sum(speeches) FROM \`$DB\`.hansard_files FINAL)"
assert_query "a day is loaded once per chamber" "
    SELECT count() = uniqExact((chamber, date)) FROM \`$DB\`.hansard_files FINAL"

# The record starts with the 1919 session and reaches the last sitting day. Parliament does
# not sit in August, so 'recent' means within a couple of months rather than days.
assert_query "the record runs from 1919 to the present" "
    SELECT min(date) < '1925-01-01' AND max(date) >= today() - INTERVAL 90 DAY
    FROM \`$DB\`.hansard_speeches"
assert_query "the Commons is the bulk of it" "
    SELECT countIf(chamber = 'commons') / count() > 0.4 FROM \`$DB\`.hansard_speeches"

# All nine series, or the backfill stopped part-way and nothing else here would say so: the
# row counts, the date range and the Commons share are all satisfied by Commons alone. This
# is the check that catches a load that gave up in the middle.
assert_query "all nine series are loaded" "
    SELECT uniqExact(chamber) = 9 FROM \`$DB\`.hansard_files FINAL"

# Only the newest scrape of a day should be present. An older one is a file of redirects and
# would contribute nothing, so a day with speeches from two versions means the index picked
# the wrong file.
assert_query "one scrape version a day" "
    SELECT count() = uniqExact((chamber, date)) FROM (
        SELECT DISTINCT chamber, date, scrape_version FROM \`$DB\`.hansard_speeches)"

# The parse carries headings forward from the last one seen, so a speech with neither heading
# means the walk lost its place. A few genuinely have none at the very start of a day.
assert_query "speeches sit under a heading" "
    SELECT countIf(major_heading = '' AND minor_heading = '') / count() < 0.1
    FROM \`$DB\`.hansard_speeches"
assert_query "most speeches name a speaker" "
    SELECT countIf(speaker_name != '') / count() > 0.8 FROM \`$DB\`.hansard_speeches"
assert_query "speeches carry text, not markup" "
    SELECT countIf(empty(text)) = 0 AND countIf(position(text, '</p>') > 0) = 0
    FROM \`$DB\`.hansard_speeches"

# person_id is only matched for the modern era; see the README. This holds the modern rate up
# so that a change in the scrape's matching would show.
assert_query "modern speeches are attributed to a person" "
    SELECT countIf(person_id > 0) / count() > 0.8
    FROM \`$DB\`.hansard_speeches WHERE date >= '2010-01-01' AND speaker_name != ''"

monitor_finish
