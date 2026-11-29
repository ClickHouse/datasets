#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

S="\`$DB\`.georoc_samples"
V="\`$DB\`.georoc_values"
F="\`$DB\`.georoc_files"
R="\`$DB\`.georoc_references"

# The ten tectonic-setting compilations alone were 534,611 rows in 435 files in the 2026-09
# release (pofatu/georoc-data's index of it); Minerals and Melt Inclusions add to that.
assert_min_rows georoc_samples 500000
assert_min_rows georoc_values 10000000
assert_min_rows georoc_references 20000

# The reconciliation, per file: the table holds exactly the rows and values the loader read.
assert_query "every file holds the rows and values its ledger row counted" "
    SELECT count() = 0 FROM (
        SELECT f.file, f.data_rows, f.value_rows, ifNull(s.c, 0) AS c, ifNull(v.c, 0) AS vc
        FROM $F AS f
        LEFT JOIN (SELECT file, count() AS c FROM $S GROUP BY file) AS s USING (file)
        LEFT JOIN (SELECT file, count() AS c FROM $V GROUP BY file) AS v USING (file)
        WHERE f.data_rows != c OR f.value_rows != vc)"
assert_query "no row comes from a file outside the ledger" "
    SELECT count() = 0 FROM $S WHERE file NOT IN (SELECT file FROM $F)"
assert_query "the samples' value counts add up to georoc_values" "
    SELECT (SELECT sum(value_count) FROM $S) = (SELECT count() FROM $V)"
assert_unique georoc_samples "file, row"
# The rock files carry GEOROC's UNIQUE_ID; the mineral and inclusion files have none.
assert_query "unique_id, where there is one, is unique within each file" "
    SELECT max(c) = 1 FROM (SELECT count() AS c FROM $S WHERE unique_id != '' GROUP BY file, unique_id)"

# Against the source: every compilation the loader asks for is in the ledger, with the version
# GRO.data serves now. A release since the last load shows here until the next update loads it;
# GRO.data being unreachable is reported as such rather than as a stale table.
current="$(GRODATA_TRIES=2 georoc_py grodata.py manifest "${GEOROC_ALL_DOIS[@]}" 2>/dev/null | cut -f1,3 | sort -u | tr '\t\n' ': ' || true)"
if [ -n "$current" ]; then
    assert_query "the ledger has every compilation at GRO.data's current version ($current)" "
        SELECT arraySort(groupUniqArray(doi || ':' || version)) = arraySort(splitByChar(' ', trim('$current')))
        FROM $F"
else
    monitor_fail "GRO.data did not answer the metadata requests; the version check could not run"
fi
assert_query "every compilation of lib.sh is loaded" "
    SELECT uniqExact(doi) = ${#GEOROC_ALL_DOIS[@]} FROM $F"

# References: nearly every citation resolves (GEOROC's list can lag a file by a few new papers).
assert_query "at least 99.5% of cited reference ids are in georoc_references" "
    SELECT countIf(id NOT IN (SELECT id FROM $R)) / count() < 0.005
    FROM (SELECT DISTINCT arrayJoin(citations) AS id FROM $S)"

# Shape: whole-rock SiO2 in wt% is a percentage, and most rows have a position.
assert_query "whole-rock SiO2 lies between 0 and 100 wt%" "
    SELECT countIf(sio2 BETWEEN 0 AND 100) / count() > 0.999 FROM $S WHERE sio2 IS NOT NULL"
assert_query "most rows have coordinates" "
    SELECT countIf(latitude IS NOT NULL) / count() > 0.9 FROM $S"
assert_query "nearly every value cell is a number" "
    SELECT countIf(value IS NULL) / count() < 0.01 FROM $V"
monitor_finish
