#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows hansard_speeches 1000000
assert_min_rows hansard_files 10000

# The ledger counts what each day's XML parsed to; the table counts what was kept. A handful of
# days emit the same (chamber, date, seq) twice and the rebuild of 2026-11-14 kept one of each,
# so the table sits 183 rows below the ledger out of 11,304,521. Not equality, then, but a
# bound tight enough that a lost day - the smallest is thousands of speeches - still shows.
assert_query "the table holds what the ledger counted" "
    WITH (SELECT count() FROM \`$DB\`.hansard_speeches) AS tbl,
         (SELECT sum(speeches) FROM \`$DB\`.hansard_files FINAL) AS ledger
    SELECT tbl <= ledger AND (ledger - tbl) / ledger < 0.0001"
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
#
# Two thirds, not four fifths. Measured 2026-11-15 across the whole modern record: 68.9%, and
# it is about that in every chamber TheyWorkForYou matches at all - Commons 66.8%, Lords 68.4%,
# Northern Ireland 60.7% - while Scotland is 0%, because the Scottish Parliament scrape carries
# no person ids. 0.8 was never met by this data. 0.6 still catches matching breaking.
assert_query "modern speeches are attributed to a person" "
    SELECT countIf(person_id > 0) / count() > 0.6
    FROM \`$DB\`.hansard_speeches WHERE date >= '2010-01-01' AND speaker_name != ''"

monitor_finish
