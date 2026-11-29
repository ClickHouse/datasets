#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

# The latest ledger row of each table.
LATEST="SELECT table_name, argMax(rows_loaded, loaded_at) AS rows_loaded, argMax(lines, loaded_at) AS lines,
               argMax(malformed, loaded_at) AS malformed, argMax(zip_last_modified, loaded_at) AS zip_last_modified
        FROM \`$DB\`.msha_files FINAL GROUP BY table_name"

################################################################################
# Every data set, each holding exactly the file it was loaded from
################################################################################

expected="$(msha_all_tables | wc -l)"
assert_query "all $expected MSHA data sets are in the ledger" "
    SELECT count() = $expected FROM ($LATEST)"
for t in $(msha_all_tables); do
    table_exists "msha_$t" || { monitor_fail "table msha_$t does not exist"; continue; }
    # MSHA replaces each file whole and so does the loader, so the table is the last file, exactly.
    assert_query "msha_$t holds exactly the rows of its last file" "
        SELECT (SELECT count() FROM \`$DB\`.msha_$t) = rows_loaded AND rows_loaded = lines - malformed AND rows_loaded > 0
        FROM ($LATEST) WHERE table_name = '$t'"
done
assert_query "no file had more than a handful of malformed lines" "
    SELECT max(malformed) <= 10 FROM ($LATEST)"

# Against the source, now: the Last-Modified MSHA serves for each zip must not be more than eight
# days newer than the one loaded. MSHA regenerates on Fridays and the update runs on Saturdays, so
# a gap of more than a week means a load has been refused (layout drift, conversion failures) or
# the cron has stopped.
for t in $(msha_all_tables); do
    lm="$(curl -fsSIL --max-time 60 "$MSHA_BASE/$(msha_zip_of "$t").zip" 2>/dev/null \
          | sed -n -E 's/^[Ll]ast-[Mm]odified: *(.*)/\1/p' | tr -d '\r' | tail -n1)" || lm=""
    if [ -z "$lm" ]; then monitor_fail "$t: could not read the Last-Modified of $(msha_zip_of "$t").zip"; continue; fi
    assert_query "$t: the loaded file is within eight days of the one MSHA serves ($lm)" "
        SELECT parseDateTimeBestEffort('$lm') - zip_last_modified <= 8 * 86400 FROM ($LATEST) WHERE table_name = '$t'"
done
assert_query "MSHA has published within the last three weeks" "
    SELECT max(zip_last_modified) >= now() - INTERVAL 21 DAY FROM ($LATEST)"

################################################################################
# Shape: these catch a column that has shifted or a decoding that went wrong
################################################################################

assert_unique msha_mines mine_id
assert_unique msha_address_of_record mine_id
assert_unique msha_accidents document_no
assert_unique msha_assessed_violations violation_no
# Not quite unique in MSHA's own files (measured 2026-11-27): one inspection event appears twice,
# 51 violation numbers twice. A conference covers several citations, so it repeats by design.
assert_query "inspection event numbers are unique but for a handful" "
    SELECT count() - uniqExact(event_no) <= 20 FROM \`$DB\`.msha_inspections"
assert_query "violation numbers are unique but for a few dozen" "
    SELECT count() - uniqExact(violation_no) <= 500 FROM \`$DB\`.msha_violations"
assert_query "every table's text is valid UTF-8 (the Windows-1252 repair ran)" "
    SELECT countIf(NOT isValidUTF8(current_mine_name) OR NOT isValidUTF8(directions_to_mine)) = 0 FROM \`$DB\`.msha_mines"
assert_query "mine ids are seven digits" "
    SELECT countIf(NOT match(mine_id, '^[0-9]{7}\$')) = 0 FROM \`$DB\`.msha_mines"
assert_query "mines are coal or metal/non-metal" "
    SELECT countIf(coal_metal_ind NOT IN ('C', 'M')) = 0 FROM \`$DB\`.msha_mines"
assert_query "most mines with coordinates are in the US" "
    SELECT countIf(latitude BETWEEN 13 AND 72 AND longitude BETWEEN -180 AND -60) / count() > 0.98
    FROM \`$DB\`.msha_mines WHERE latitude IS NOT NULL AND latitude != 0"
assert_query "accidents start in 2000 and reach the last two months" "
    SELECT min(accident_dt) >= '2000-01-01' AND min(accident_dt) < '2000-02-01' AND max(accident_dt) >= today() - 60
    FROM \`$DB\`.msha_accidents"
assert_query "violations reach the last month" "
    SELECT max(violation_issue_dt) >= today() - 31 FROM \`$DB\`.msha_violations"
assert_query "nearly every violation's mine is in msha_mines" "
    SELECT countIf(mine_id NOT IN (SELECT mine_id FROM \`$DB\`.msha_mines)) / count() < 0.001 FROM \`$DB\`.msha_violations"
assert_query "nearly every violation's inspection is in msha_inspections" "
    SELECT countIf(event_no NOT IN (SELECT event_no FROM \`$DB\`.msha_inspections)) / count() < 0.01 FROM \`$DB\`.msha_violations"
assert_query "proposed penalties parse and are plausible" "
    SELECT countIf(proposed_penalty_amt IS NULL) = 0 AND max(proposed_penalty_amt) < 10000000 AND quantile(0.5)(proposed_penalty_amt) BETWEEN 50 AND 1000
    FROM \`$DB\`.msha_assessed_violations"
assert_query "coal production is reported in the quarterly file" "
    SELECT sumIf(coal_production, cal_yr = 2010) BETWEEN 500000000 AND 1500000000 FROM \`$DB\`.msha_mines_prod_quarterly"
monitor_finish
