#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 2h
# disk: 5G
# Loads all three global mining-area maps: Maus et al. v1 (21,060 polygons) and v2 (44,929) from
# PANGAEA and Tang & Werner (74,548) from Zenodo. About 360 MB down, most of it the Tang & Werner
# shapefile, and ten minutes or so. Staged and swapped, so it is safe to run again.
#
# Smoke tests only:
#   MF_SKIP_TANG_WERNER=1   load the two Maus releases and skip the 300 MB shapefile
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse python3 curl unzip
create_tables
mf_run
log "done: $(ch_query "SELECT arrayStringConcat(groupArray(source || ' ' || toString(n)), ', ') FROM (SELECT source, count() AS n FROM \`$DB\`.mining_polygons GROUP BY source ORDER BY source)")"
