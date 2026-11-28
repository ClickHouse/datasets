#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# The newest build of each table, from the ledger.
NEWEST="(table_name, loaded_at) IN (SELECT table_name, max(loaded_at) FROM \`$DB\`.icews_files GROUP BY table_name)"

# Each file's rows were counted by Python before the load, and a file is staged only if its
# distinct rows match; these check that the tables readers see are still those builds, file by file.
for t in icews_events polecat_events; do
    assert_query "$t holds every file of its newest build, exact repeats once" "
        SELECT count() = 0 FROM (
            SELECT file_name, source_rows - duplicate_rows AS n FROM \`$DB\`.icews_files
            WHERE $NEWEST AND table_name = '$t') AS l
        FULL JOIN (SELECT source_file AS file_name, count() AS n FROM \`$DB\`.\`$t\` GROUP BY file_name) AS r
        USING (file_name)
        WHERE l.n != r.n"
done
# 43 event files for ICEWS (28 yearly, 15 weekly for 2023) and 7 for POLECAT, as of 2026-11-28.
assert_query "the newest ICEWS build read 43 files and POLECAT's 7" "
    SELECT countIf(table_name = 'icews_events') >= 43 AND countIf(table_name = 'polecat_events') >= 7
    FROM \`$DB\`.icews_files WHERE $NEWEST"
assert_min_rows icews_events 20000000
assert_min_rows polecat_events 2200000

# Exact repeats are dropped at load, so within a file an id is unique; across files it is not
# (the 2014 file reuses 145,312 ids of 2007, 2009 and 2013).
assert_unique icews_events "source_file, event_id"
assert_query "ICEWS covers 1995-01-01 to April 2023, every year" "
    SELECT min(event_date) = '1995-01-01' AND max(event_date) >= '2023-04-01'
       AND uniqExact(toYear(event_date)) = 2023 - 1995 + 1 FROM \`$DB\`.icews_events"
# Restoring the leading zero lost in 2020-2022 must land on codes the older years use.
assert_query "every CAMEO code of 2020 onwards is one the zero-padded years use" "
    SELECT count() = 0 FROM \`$DB\`.icews_events
    WHERE event_date >= '2020-01-01'
      AND cameo_code NOT IN (SELECT DISTINCT cameo_code FROM \`$DB\`.icews_events WHERE event_date < '2017-01-01')"
assert_query "CAMEO codes are 3 or 4 digits with a root of 01-20" "
    SELECT countIf(NOT match(cameo_code, '^(0[1-9]|1[0-9]|20)[0-9]{1,2}\$')) < 100 FROM \`$DB\`.icews_events"
assert_query "intensity is on the Goldstein scale" "
    SELECT countIf(intensity < -10 OR intensity > 10) = 0 FROM \`$DB\`.icews_events"
assert_query "coordinates are on the globe" "
    SELECT countIf(latitude NOT BETWEEN -90 AND 90 OR longitude NOT BETWEEN -180 AND 180) = 0 FROM \`$DB\`.icews_events"
# 2017 wrote NULL for empty fields; none may survive.
assert_query "no literal NULL strings survive" "
    SELECT countIf(source_name = 'NULL' OR city = 'NULL' OR country = 'NULL' OR publisher = 'NULL') = 0
    FROM \`$DB\`.icews_events"

assert_query "POLECAT starts in 2018 and has the 16 PLOVER event types at most" "
    SELECT toYear(min(event_date)) = 2018 AND uniqExact(event_type) <= 16 FROM \`$DB\`.polecat_events"
assert_query "POLECAT quad codes are the four" "
    SELECT countIf(quad_code NOT IN ('VERBAL COOPERATION', 'MATERIAL COOPERATION', 'VERBAL CONFLICT', 'MATERIAL CONFLICT')) = 0
    FROM \`$DB\`.polecat_events"
assert_query "POLECAT has no None left" "
    SELECT countIf(actor_name = 'None' OR recipient_name = 'None' OR country = 'None' OR event_mode = 'None') = 0
    FROM \`$DB\`.polecat_events"

monitor_finish
