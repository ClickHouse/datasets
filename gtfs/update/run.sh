#!/usr/bin/env bash
# runner: inline
# mode: daemon
# Polls the feeds in GTFS_FEEDS ("name=url,name=url"; default MBTA) every GTFS_INTERVAL seconds (default 15).
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
ensure_prereqs clickhouse python3 pip
pip_install gtfs-realtime-bindings protobuf
create_tables
while :; do
    python3 "$DATASET_DIR/update/poll.py" | ch --query "INSERT INTO \`$DB\`.gtfs_vehicle_positions (timestamp, lat, lon, feed, vehicle_id, route_id, trip_id, bearing, speed) FORMAT TSV" || warn "poll failed"
    sleep "${GTFS_INTERVAL:-15}"
done
