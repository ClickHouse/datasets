#!/usr/bin/env bash
# runner: inline
# cpu: 16
# memory: 128G
# disk: 10G
# mode: once
# timeout: 72h
# Loads the Star Schema Benchmark at scale factor 1000 and builds the denormalised flat table.
# See lib/ssb.sh for where the data comes from and why it is not generated here.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$REPO_ROOT/lib/ssb.sh"
ensure_prereqs clickhouse git make gcc
create_tables
cd "$WORK_DIR"
ssb_load_tables 1000 ssb_sf1000
ssb_load_date 1000 ssb_sf1000
ssb_build_flat ssb_sf1000
log "done: $(printf "%'d" "$(table_rows ssb_sf1000_lineorder)") lineorder rows"
