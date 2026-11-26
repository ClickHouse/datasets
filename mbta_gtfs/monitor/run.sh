#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

# The MBTA publishes a new schedule version every few days (115 in 2025).
assert_query "a schedule version came into effect in the last 10 days" \
    "SELECT max(gtfs_active_date) >= today() - 10 FROM \`$DB\`.mbta_gtfs_feed_info"

for f in $MBTA_GTFS_FILES; do
    assert_query "mbta_gtfs_$f holds exactly the rows its ledger entries record" \
        "SELECT (SELECT count() FROM \`$DB\`.mbta_gtfs_$f) = (SELECT sum(rows) FROM \`$DB\`.mbta_gtfs_files FINAL WHERE file = '$f') AND (SELECT count() FROM \`$DB\`.mbta_gtfs_$f) > 0"
done

# The archive cannot be listed, so a GTFS file LAMP starts publishing would never be loaded. Ask for
# the names of the GTFS reference and the MBTA extensions this dataset does not have.
y="$(date -u +%Y)"
for f in attributions booking_rules fare_attributes fare_leg_join_rules fare_rules frequencies location_group_stops \
         location_groups networks rider_categories route_networks translations trip_properties trip_properties_definitions \
         service_alerts stop_features; do
    code="$(curl -s -o /dev/null -w '%{http_code}' -I --max-time 60 "$MBTA_GTFS_BASE/$y/$f.parquet")"
    case "$code" in
        403|404) ;;
        200) monitor_fail "the archive now has $f.parquet for $y, which mbta_gtfs does not load" ;;
        *) log "could not check $f.parquet (HTTP $code)" ;;
    esac
done
monitor_finish
