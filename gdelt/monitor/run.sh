#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows gdelt_events 400000
assert_min_rows gdelt_files 1

# The ledger holds the row count of every unit as query_log reported it. This reconciliation is
# what caught the insert silently landing one row instead of 430,941: FORMAT Native matches
# columns by name, and unaliased expressions matched nothing while still exiting zero.
# FINAL on the table, and a proportional tolerance rather than a flat thousand.
#
# gdelt_events is a ReplacingMergeTree on (version, day, global_event_id). Without FINAL the
# count is whatever the merges have reached - it was 909,319 rows above the ledger on
# 2026-11-14 and the difference is not data. With FINAL it is 30,627 rows *below*, which is
# also not an error: the ledger counts rows inserted and the table counts keys kept, and GDELT
# republishes an event inside the same day often enough to account for three hundredths of a
# per mille. A flat thousand was never going to survive a table approaching a billion rows.
assert_query "the events table holds what the ledger says was inserted" "
    WITH (SELECT count() FROM \`$DB\`.gdelt_events FINAL) AS tbl,
         (SELECT sum(rows_loaded) FROM \`$DB\`.gdelt_files FINAL WHERE kind='events') AS ledger
    SELECT tbl <= ledger AND (ledger - tbl) / ledger < 0.0005"
assert_query "a unit is loaded once" "
    SELECT count() = uniqExact((kind, version, stem)) FROM \`$DB\`.gdelt_files FINAL"

# The two generations differ by three geo fields and by SOURCEURL. Reading one at the other's
# offsets would shift every geo column by one and put latitudes into country codes, so these are
# the checks that the offsets are right.
assert_query "coordinates are possible" "
    SELECT countIf(abs(action_geo_lat) > 90 OR abs(action_geo_long) > 180) = 0 FROM \`$DB\`.gdelt_events"
assert_query "country codes look like country codes" "
    SELECT countIf(action_geo_country_code != '' AND NOT match(action_geo_country_code, '^[A-Z]{2}$')) / count() < 0.05
    FROM \`$DB\`.gdelt_events"
assert_query "adm2 is a 2.0-only field" "
    SELECT countIf(version = '1.0' AND action_geo_adm2_code != '') = 0 FROM \`$DB\`.gdelt_events"
assert_query "quad_class is one of CAMEO's four" "
    SELECT countIf(quad_class NOT IN (0,1,2,3,4)) = 0 FROM \`$DB\`.gdelt_events"
assert_query "goldstein is on its documented scale" "
    SELECT min(goldstein_scale) >= -10 AND max(goldstein_scale) <= 10
    FROM \`$DB\`.gdelt_events WHERE goldstein_scale IS NOT NULL"
assert_query "tone is a percentage-like score" "
    SELECT min(avg_tone) >= -100 AND max(avg_tone) <= 100
    FROM \`$DB\`.gdelt_events WHERE avg_tone IS NOT NULL"
# On the whole sort key, with FINAL. GDELT's own identity for an event is (version, day,
# global_event_id) - that is what the table is keyed on, and an event the source republishes on
# a later day is a second row there by design. Grouping by (version, global_event_id) asked a
# question about GDELT's editorial habits rather than about the load, and asking it without
# FINAL asked it of an unmerged table as well.
assert_query "an event appears once per day and generation" "
    SELECT countIf(n > 1) = 0 FROM (
        SELECT version, day, global_event_id, count() AS n FROM \`$DB\`.gdelt_events FINAL
        GROUP BY version, day, global_event_id
        SETTINGS max_bytes_before_external_group_by = 3000000000,
                 optimize_aggregation_in_order = 1)"
assert_query "days are inside GDELT's range" "
    SELECT min(day) >= toDate('1979-01-01') AND max(day) <= today() + 1
    FROM \`$DB\`.gdelt_events WHERE day > toDate('1970-01-02')"
monitor_finish
