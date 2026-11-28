#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

NEWEST="(SELECT max(build) FROM \`$DB\`.ucdp_files)"

# The ledger holds the row count of every source file, taken with Python's csv module before the
# load; the build refuses to swap unless each staged table matches it. These check that what
# readers see is still that build, table by table.
for t in ucdp_ged ucdp_ged_candidate ucdp_conflicts ucdp_dyads ucdp_nonstate ucdp_onesided \
         ucdp_battle_deaths ucdp_battle_deaths_conflict ucdp_actors; do
    assert_query "$t holds exactly the rows of its source files in the newest build" "
        SELECT (SELECT sum(source_rows) FROM \`$DB\`.ucdp_files WHERE build = $NEWEST AND table_name = '$t')
             = (SELECT count() FROM \`$DB\`.\`$t\`) AND (SELECT count() FROM \`$DB\`.\`$t\`) > 0"
done
assert_query "every candidate release holds exactly the rows of its file" "
    SELECT count() = 0 FROM (
        SELECT release, source_rows FROM \`$DB\`.ucdp_files WHERE build = $NEWEST AND table_name = 'ucdp_ged_candidate') AS l
    FULL JOIN (SELECT release, count() AS n FROM \`$DB\`.ucdp_ged_candidate GROUP BY release) AS t USING (release)
    WHERE l.source_rows != t.n"

# 417,968 events in GED 26.1; a yearly release only ever adds a year.
assert_min_rows ucdp_ged 400000
assert_unique ucdp_ged id
assert_unique ucdp_ged_candidate "release, id"
assert_query "GED starts in 1989 and reaches one of the last two years" "
    SELECT min(date_start) = '1989-01-01' AND max(year) >= toYear(now()) - 2 FROM \`$DB\`.ucdp_ged"
assert_query "the GED version is the same in every yearly file" "
    SELECT uniqExact(release) = 1 FROM \`$DB\`.ucdp_files
    WHERE build = $NEWEST AND table_name != 'ucdp_ged_candidate'"

# Candidate: one monthly release for every month since January 2018 up to the newest - the page
# misled the loader once (the 26.0.9 link pointed at 26.0.8), and a missing month shows here.
assert_query "a monthly candidate release for every month since 2018-01" "
    SELECT uniqExact(period_start) = dateDiff('month', toDate('2018-01-01'), max(period_start)) + 1
    FROM \`$DB\`.ucdp_ged_candidate WHERE release_kind = 'monthly'"
# The October 2026 release appeared on November 21; seventy-five days catches an updater that
# has stopped without paging on a late release.
assert_query "the newest candidate release is recent" "
    SELECT max(period_end) >= today() - 75 FROM \`$DB\`.ucdp_ged_candidate"

# Positional reading means a shifted column would fill the wrong fields rather than empty ones.
# best is always the sum of the four death columns (exactly, in every row of GED 26.1 and every
# candidate release). low and high do not always bracket it - 1,419 GED events have low > best
# and 3,691 have best > high - so they are not checked against it.
for t in ucdp_ged ucdp_ged_candidate; do
    assert_query "$t: best is the sum of the four death columns" "
        SELECT countIf(best != deaths_a + deaths_b + deaths_civilians + deaths_unknown) = 0 FROM \`$DB\`.\`$t\`"
    assert_query "$t: coordinates are on the globe" "
        SELECT countIf(latitude NOT BETWEEN -90 AND 90 OR longitude NOT BETWEEN -180 AND 180) = 0 FROM \`$DB\`.\`$t\`"
    assert_query "$t: type of violence is 1, 2 or 3 (4 only in early candidate releases)" "
        SELECT countIf(type_of_violence NOT IN (1, 2, 3, 4)) = 0 FROM \`$DB\`.\`$t\`"
    assert_query "$t: an event ends on or after the day it starts, and in its year" "
        SELECT countIf(date_end < date_start OR toYear(date_start) != year) = 0 FROM \`$DB\`.\`$t\`"
done
# Candidate releases carry unreviewed codes (where_prec 99, date_prec 0, event_clarity 3) and a few
# events with coordinates but no geom_wkt; GED, after review, has none of them.
assert_query "GED precision codes are in range" "
    SELECT countIf(where_prec NOT BETWEEN 1 AND 7 OR date_prec NOT BETWEEN 1 AND 5 OR event_clarity NOT IN (1, 2)) = 0
    FROM \`$DB\`.ucdp_ged"
# A source defect, measured on GED 26.1: 80 events carry latitude and longitude the wrong way
# round relative to their own geom_wkt (POINT (5.37038 17.01624) with latitude 5.37038, in Mali).
# They are loaded as published; many more would mean a column has shifted.
assert_query "GED coordinates agree with geom_wkt, but for a few swapped by the source" "
    SELECT countIf(latitude IS NOT NULL AND (
               abs(toFloat64OrZero(extract(geom_wkt, '^POINT \\\\((\\\\S+) ')) - longitude) > 1e-6
            OR abs(toFloat64OrZero(extract(geom_wkt, ' (\\\\S+)\\\\)\$')) - latitude) > 1e-6)) < 500
    FROM \`$DB\`.ucdp_ged"
assert_query "GED regions are the five UCDP regions" "
    SELECT countIf(region NOT IN ('Africa', 'Americas', 'Asia', 'Europe', 'Middle East')) = 0 FROM \`$DB\`.ucdp_ged"
assert_query "GED type of violence is never 4" "
    SELECT countIf(type_of_violence = 4) = 0 FROM \`$DB\`.ucdp_ged"

assert_query "the armed conflict dataset starts in 1946 and every year since has a conflict" "
    SELECT min(year) = 1946 AND uniqExact(year) = max(year) - 1946 + 1 FROM \`$DB\`.ucdp_conflicts"
assert_query "conflict codes are in range" "
    SELECT countIf(incompatibility NOT IN (1, 2, 3) OR type_of_conflict NOT BETWEEN 1 AND 4
                   OR intensity_level NOT IN (1, 2)) = 0 FROM \`$DB\`.ucdp_conflicts"
assert_query "every dyad belongs to a conflict in the conflict dataset" "
    SELECT countIf(conflict_id NOT IN (SELECT conflict_id FROM \`$DB\`.ucdp_conflicts)) = 0 FROM \`$DB\`.ucdp_dyads"
assert_query "battle deaths: low <= best <= high" "
    SELECT countIf(bd_low > bd_best OR bd_best > bd_high) = 0 FROM \`$DB\`.ucdp_battle_deaths"
assert_query "battle deaths summed per conflict agree with the dyad level" "
    SELECT (SELECT sum(bd_best) FROM \`$DB\`.ucdp_battle_deaths) = (SELECT sum(bd_best) FROM \`$DB\`.ucdp_battle_deaths_conflict)"
assert_unique ucdp_actors actor_id

monitor_finish
