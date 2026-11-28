#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# 19,786,832 volumes in the 2026-11-01 file.
assert_min_rows hathitrust_volumes 19000000
assert_query "the table matches the newest snapshot row" "
    SELECT (SELECT volumes FROM \`$DB\`.hathitrust_snapshots FINAL ORDER BY file_date DESC LIMIT 1)
         = (SELECT count() FROM \`$DB\`.hathitrust_volumes)"
# A full file every first of the month; the update asks daily. 40 days covers one late file.
assert_query "the file is recent" "
    SELECT max(file_date) >= today() - 40 FROM \`$DB\`.hathitrust_snapshots FINAL"
assert_unique hathitrust_volumes htid

# The load is positional (TSVRaw) and checks the field list first; these catch a shift that got
# past it, because each column has a closed vocabulary or a shape.
assert_query "access is allow or deny" "
    SELECT arraySort(groupUniqArray(access)) = ['allow', 'deny'] FROM \`$DB\`.hathitrust_volumes"
assert_query "htids are namespace.id" "
    SELECT countIf(NOT match(htid, '^[a-z0-9]+\\\\.')) = 0 FROM \`$DB\`.hathitrust_volumes"
assert_query "rights are rights codes" "
    SELECT countIf(rights NOT IN ('pd', 'pdus', 'pd-pvt', 'ic', 'icus', 'ic-world', 'und', 'und-world', 'op', 'nobody',
                                  'orph', 'orphcand', 'umall', 'opb', 'supp')
                   AND NOT startsWith(rights, 'cc-')) = 0
    FROM \`$DB\`.hathitrust_volumes"
assert_query "open volumes are open for an open reason" "
    SELECT countIf(access = 'allow' AND rights IN ('ic', 'und', 'nobody')) / count() < 0.001
    FROM \`$DB\`.hathitrust_volumes"
assert_query "most volumes have an OCLC number" "
    SELECT countIf(notEmpty(oclc_num)) / count() > 0.9 FROM \`$DB\`.hathitrust_volumes"
assert_query "titles were read" "
    SELECT countIf(title != '') / count() > 0.99 FROM \`$DB\`.hathitrust_volumes"
assert_query "rights dates are years or 9999" "
    SELECT countIf(rights_date_used != 9999 AND (rights_date_used < 1000 OR rights_date_used > toYear(today()) + 1)) / count() < 0.001
    FROM \`$DB\`.hathitrust_volumes"
assert_query "a rights determination was made in the last two months" "
    SELECT max(rights_timestamp) >= now() - INTERVAL 60 DAY FROM \`$DB\`.hathitrust_volumes"

monitor_finish
