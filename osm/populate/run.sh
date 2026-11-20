#!/usr/bin/env bash
# runner: machine
# cpu: 16
# memory: 64G
# disk: 50G
# mode: once
# timeout: 240h
# Imports the OSM node tables from the ClickHouse Cloud service the adsb.exposed pipeline writes to.
#
# `populate/from-upstream.sh` is the loader that builds these from the planet exports directly. It
# is correct and it is what `update/run.sh` continues from, but a full-history planet parse is days
# of work for a result that already exists in parsed form, so the initial fill is a copy.
#
# Current nodes and their full version history, plus the two samples. Our Mercator expression
# clamps latitude to the projection limit and the source's does not for the current-node table,
# but no row in any of them is outside it (checked 2026-11-20), so the sort keys agree exactly and
# the per-slice count verification is meaningful.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$REPO_ROOT/lib/cloud-import.sh"
ensure_prereqs clickhouse
CLOUD_PREFIX=ADSB cloud_require
create_tables
mkdir -p "$WORK_DIR"
export CLOUD_PREFIX=ADSB
MORTON='mortonEncode(mercator_x, mercator_y)'

cloud_copy osm_mercator_sample100 osm_nodes_sample100 "$MORTON" osm_mercator_sample100 "${OSM_CHUNKS_S100:-8}"
cloud_copy osm_mercator_sample10  osm_nodes_sample10  "$MORTON" osm_mercator_sample10  "${OSM_CHUNKS_S10:-16}"
cloud_copy osm_mercator           osm_nodes           "$MORTON" osm_mercator_sample100 "${OSM_CHUNKS:-64}"
cloud_copy osm_history_mercator   osm_nodes_history   "$MORTON" osm_history_mercator_sample10 "${OSM_CHUNKS_HIST:-64}"
log "done: $(printf "%'d" "$(table_rows osm_nodes)") nodes, $(printf "%'d" "$(table_rows osm_nodes_history)") versions"
