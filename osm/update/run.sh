#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 12 * * 3
# timeout: 72h
# Rebuilds the tables when a new planet (weekly) or history (weekly, rebuilt here monthly) export appears.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$LIB_DIR/geo.sh"; source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl
create_tables
v="$(osm_source_version "$OSM_PLANET")"
if [ "$v" != "$(state_get planet_version)" ]; then log "new planet export: $v"; osm_rebuild_nodes; state_set planet_version "$v"; else log "planet export unchanged"; fi
if [ "$(date -u +%d)" -le 7 ]; then
    v="$(osm_source_version "$OSM_HISTORY")"
    if [ "$v" != "$(state_get history_version)" ]; then log "new history export: $v"; osm_rebuild_history; state_set history_version "$v"; fi
fi
