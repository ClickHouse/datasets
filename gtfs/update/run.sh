#!/usr/bin/env bash
# runner: inline
# mode: daemon
# Polls the feeds in GTFS_FEEDS ("name=url,name=url"; default MBTA) every GTFS_INTERVAL seconds (default 15).
#
# One INSERT per GTFS_BATCH seconds (default 300), not one per poll. The table lives on an R2
# plain_rewritable disk where every part is a directory of objects, and a part every 15 seconds is
# 5,760 a day for a few hundred kilobytes of data. A streaming INSERT publishes nothing until it
# ends, so the batch length is also the table's freshness; the monitor allows 10 minutes.
#
# Only reports not already in the table are written: poll.py remembers the last timestamp of each
# vehicle, and every cycle seeds that memory from the table, so a restart costs no duplicates.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
ensure_prereqs clickhouse python3 pip
python3 -c "from google.transit import gtfs_realtime_pb2" 2>/dev/null \
    || pip3 install -q --break-system-packages gtfs-realtime-bindings protobuf
create_tables
seen="$(mktemp)"; trap 'rm -f "$seen"' EXIT
while :; do
    ch_query "SELECT feed, vehicle_id, toUnixTimestamp(max(timestamp)) FROM \`$DB\`.gtfs_vehicle_positions
              WHERE timestamp >= now() - INTERVAL 2 HOUR GROUP BY feed, vehicle_id FORMAT TSV" >"$seen" \
        || { warn "could not read the last positions; retrying"; sleep 30; continue; }
    # -P: nothing on the import path from the script's directory or the current one.
    if python3 -P "$DATASET_DIR/update/poll.py" "$seen" "${GTFS_BATCH:-300}" "${GTFS_INTERVAL:-15}" \
        | ch --max_insert_block_size 10000000 --min_insert_block_size_rows 10000000 --min_insert_block_size_bytes 1000000000 \
             --query "INSERT INTO \`$DB\`.gtfs_vehicle_positions (timestamp, lat, lon, feed, vehicle_id, vehicle_label, route_id, trip_id,
                      direction_id, start_date, start_time, schedule_relationship, stop_id, current_stop_sequence, current_status,
                      occupancy_status, occupancy_percentage, bearing, speed) FORMAT TSV"
    then :; else warn "cycle failed (poll ${PIPESTATUS[0]}, insert ${PIPESTATUS[1]})"; sleep 15; fi
done
