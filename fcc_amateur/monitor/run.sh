#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows fcc_amateur_licenses 1600000
assert_min_rows fcc_amateur_history 5000000
assert_min_rows fcc_amateur_files 1

# The check this dataset exists to pass.
#
# The FCC's file carries the name and home address of every one of 1.7 million licensees, and this
# table deliberately does not. That decision lives in a loader, and loaders get edited - so it is
# asserted here as well, by column name, against the actual schema. If a future change to the
# projection reintroduces one of these, this fails before anybody queries it.
assert_query "no name or street address column exists" "
    SELECT count() = 0 FROM system.columns
    WHERE database = '$DB' AND table LIKE 'fcc_amateur%'
      AND (name IN ('name', 'entity_name', 'first_name', 'last_name', 'mi', 'suffix',
                    'street_address', 'address', 'po_box', 'attention_line', 'trustee_name',
                    'phone', 'fax', 'email', 'certifier_name')
           OR name LIKE '%street%' OR name LIKE '%_name' OR name LIKE 'name_%')"
# And the kept geography really is truncated: a ZIP3 is three characters, never five.
assert_query "the ZIP is truncated to three digits" "
    SELECT countIf(length(zip3) NOT IN (0, 3)) = 0 FROM \`$DB\`.fcc_amateur_licenses"

# Two independent counters. A loader that replaces a table and writes nothing is the failure that
# matters, and the ledger is the only thing that can see it.
assert_query "the tables hold what the ledger says was inserted" "
    SELECT (SELECT count() FROM \`$DB\`.fcc_amateur_licenses)
         = (SELECT licenses_loaded FROM \`$DB\`.fcc_amateur_files FINAL ORDER BY snapshot_date DESC LIMIT 1)
       AND (SELECT count() FROM \`$DB\`.fcc_amateur_history)
         = (SELECT history_loaded FROM \`$DB\`.fcc_amateur_files FINAL ORDER BY snapshot_date DESC LIMIT 1)"
# One snapshot at a time: the table is replaced whole, so two snapshot_date values in it means a
# replace that only half happened.
assert_query "the table holds exactly one snapshot" "
    SELECT uniqExact(snapshot_date) = 1 FROM \`$DB\`.fcc_amateur_licenses"
assert_query "a licence appears once" "
    SELECT count() = uniqExact(usi) FROM \`$DB\`.fcc_amateur_licenses"

# Shape of the data, from the 2026-10-11 file. These are wide bounds: they catch a column that has
# shifted, not a week in which the numbers moved.
assert_query "most licences are active or expired" "
    SELECT countIf(status IN ('A', 'E', 'C', 'T')) / count() > 0.999 FROM \`$DB\`.fcc_amateur_licenses"
assert_query "there are between 700k and 1.2M active licences" "
    SELECT countIf(status = 'A') BETWEEN 700000 AND 1200000 FROM \`$DB\`.fcc_amateur_licenses"
assert_query "the radio service is amateur or vanity" "
    SELECT countIf(radio_service NOT IN ('HA', 'HV')) = 0 FROM \`$DB\`.fcc_amateur_licenses"
assert_query "operator classes are the ones the FCC issues" "
    SELECT countIf(operator_class NOT IN ('', 'T', 'G', 'E', 'A', 'N', 'P')) = 0
    FROM \`$DB\`.fcc_amateur_licenses"
# Technician has been the entry class since 1991 and is the largest by a long way. If it ever
# stopped being, the class column would be the first thing to suspect.
assert_query "Technician is the most common class" "
    SELECT argMax(operator_class, c) = 'T' FROM (
        SELECT operator_class, count() AS c FROM \`$DB\`.fcc_amateur_licenses
        WHERE operator_class != '' GROUP BY operator_class)"

# The dates. ULS grants begin in 1984 and a licence term is ten years, so an expiry much past
# 2040 or a grant before 1984 means the MM/DD/YYYY parse has gone wrong.
assert_query "grant dates start in 1984 and are not in the future" "
    SELECT min(grant_date) >= toDate('1984-01-01') AND max(grant_date) <= today()
    FROM \`$DB\`.fcc_amateur_licenses WHERE grant_date IS NOT NULL"
assert_query "expiry dates are within a licence term of today" "
    SELECT max(expired_date) <= today() + INTERVAL 11 YEAR
    FROM \`$DB\`.fcc_amateur_licenses WHERE expired_date IS NOT NULL"
assert_query "an expired licence has an expiry date" "
    SELECT countIf(status = 'E' AND expired_date IS NULL) / countIf(status = 'E') < 0.01
    FROM \`$DB\`.fcc_amateur_licenses"

# The history table is the time series, and its join key is the licence rather than the callsign -
# callsigns are reissued. Every history row should belong to a licence in the snapshot.
assert_query "every history row belongs to a licence in the snapshot" "
    SELECT countIf(usi NOT IN (SELECT usi FROM \`$DB\`.fcc_amateur_licenses)) / count() < 0.001
    FROM \`$DB\`.fcc_amateur_history"
assert_query "history dates run from 1999 to today" "
    SELECT min(log_date) >= toDate('1998-01-01') AND max(log_date) <= today()
    FROM \`$DB\`.fcc_amateur_history WHERE log_date IS NOT NULL"
assert_query "renewals are the most common action" "
    SELECT argMax(code, c) = 'LIREN' FROM (
        SELECT code, count() AS c FROM \`$DB\`.fcc_amateur_history GROUP BY code)"

# Weekly. Two weeks without a new snapshot means the Monday cron has stopped or the FCC has.
assert_fresh fcc_amateur_licenses snapshot_date '15 DAY'
monitor_finish
