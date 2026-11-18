#!/usr/bin/env bash
# runner: inline
# cpu: 8
# memory: 32G
# disk: 10G
# mode: once
# timeout: 8h
# Loads the Star Schema Benchmark at scale factor 10 and builds the denormalised flat table.
# See lib/ssb.sh for where the data comes from and why it is not generated here.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$REPO_ROOT/lib/ssb.sh"
ensure_prereqs clickhouse git make gcc
create_tables
cd "$WORK_DIR"
ssb_load_tables 10 ssb_sf10
ssb_load_date 10 ssb_sf10
ssb_build_flat ssb_sf10
log "done: $(printf "%'d" "$(table_rows ssb_sf10_lineorder)") lineorder rows"
