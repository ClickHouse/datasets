#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 6h
# One billion rows, generated server-side from the 413 stations in stations.tsv. About two minutes
# on an idle machine; safe to interrupt, since the generator tops up to the target rather than
# starting over.
#
#   ONEBRC_ROWS=1000000000   how many (default: the challenge's billion)
#   ONEBRC_CHUNK=50000000    rows per INSERT
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse
create_tables
brc_load_stations one_billion_row_challenge_stations "$DATASET_DIR/stations.tsv"
brc_generate one_billion_row_challenge one_billion_row_challenge_stations "$ONEBRC_ROWS" "$ONEBRC_CHUNK"
log "done: $(table_rows one_billion_row_challenge) rows"
