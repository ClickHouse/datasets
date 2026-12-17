#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 72h
# Loads all nodes, ways and relations from the current planet export and all node versions from the full-history export
# (server-side reads), then derives the road graph.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$LIB_DIR/geo.sh"; source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl
create_tables
osm_rebuild_nodes; state_set planet_version "$(osm_source_version "$OSM_PLANET")"
osm_rebuild_history; state_set history_version "$(osm_source_version "$OSM_HISTORY")"
osm_rebuild_ways
osm_rebuild_relations
osm_rebuild_road_edges
