#!/usr/bin/env bash
# runner: inline
# cpu: 16
# memory: 64G
# disk: 10G
# mode: once
# timeout: 24h
# Loads the Star Schema Benchmark at scale factor 100 and builds the denormalised flat table.
# See lib/ssb.sh for where the data comes from and why it is not generated here.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$REPO_ROOT/lib/ssb.sh"
ensure_prereqs clickhouse git make gcc
create_tables
cd "$WORK_DIR"
ssb_load_tables 100 ssb_sf100
ssb_load_date 100 ssb_sf100
ssb_build_flat ssb_sf100
log "done: $(printf "%'d" "$(table_rows ssb_sf100_lineorder)") lineorder rows"
