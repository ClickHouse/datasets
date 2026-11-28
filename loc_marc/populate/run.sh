#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 12h
# disk: 20G
# The whole 2016 retrospective: 103 files, about 6 GB of gzip, parsed eight at a time. A frozen
# snapshot, so this is the only load there is; re-running it skips every table whose files are
# all in loc_marc_files and rebuilds any other one whole.
#
#   LOC_TABLES=loc_marc_classification   only these tables (smoke tests)
#   LOC_JOBS=8                           files parsed side by side
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables

loc_run

log "done: $(table_rows loc_marc_bibliographic) bibliographic, $(table_rows loc_marc_authorities) authority, $(table_rows loc_marc_classification) classification records"
