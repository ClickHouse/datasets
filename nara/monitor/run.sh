#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows nara_descriptions 1000000
assert_min_rows nara_prefixes 100

assert_query "the table holds what the ledger counted" "
    SELECT abs(toInt64((SELECT count() FROM \`$DB\`.nara_descriptions))
             - toInt64((SELECT sum(descriptions) FROM \`$DB\`.nara_prefixes FINAL))) < 1000"
assert_query "a prefix is loaded once" "
    SELECT count() = uniqExact(prefix) FROM \`$DB\`.nara_prefixes FINAL"
assert_query "na_ids are unique" "
    SELECT count() = uniqExact(na_id) FROM \`$DB\`.nara_descriptions"

# The archival hierarchy. Everything is one of these levels, and the great majority are the
# bottom two - a record group holds series, which hold file units, which hold items.
assert_query "every row has a level of description" "
    SELECT countIf(level_of_description = '') / count() < 0.01 FROM \`$DB\`.nara_descriptions"
assert_query "levels are the ones NARA uses" "
    SELECT countIf(level_of_description NOT IN
        ('recordGroup','collection','series','fileUnit','item','')) = 0
    FROM \`$DB\`.nara_descriptions"
assert_query "items outnumber series" "
    SELECT countIf(level_of_description = 'item') > countIf(level_of_description = 'series')
    FROM \`$DB\`.nara_descriptions"

# The flattening pulls the record group out of the ancestors array. If that stopped working
# every row would read 0, and the join to a record group would be gone.
assert_query "rows know which record group they belong to" "
    SELECT countIf(record_group > 0) / count() > 0.5 FROM \`$DB\`.nara_descriptions"
assert_query "titles are present" "
    SELECT countIf(title = '') / count() < 0.01 FROM \`$DB\`.nara_descriptions"
assert_query "dates are plausible where they are given" "
    SELECT countIf(start_date > today()) / count() < 0.001
    FROM \`$DB\`.nara_descriptions WHERE start_date > '1900-01-01'"
assert_query "access restrictions are the four NARA uses" "
    SELECT countIf(access_restriction NOT IN
        ('Unrestricted','Restricted - Possibly','Restricted - Fully','Undetermined','')) = 0
    FROM \`$DB\`.nara_descriptions"

monitor_finish
