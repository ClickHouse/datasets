#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 240h
# A trillion rows. Read that again before starting it.
#
# With AWS credentials in config.env this imports Coiled's published copy from the requester-pays
# bucket - ~2.5 TB over the wire, billed to those credentials. Without them it generates an
# equivalent trillion rows from the same distribution, which on this machine runs at about 1.8
# million rows a second: roughly six days, and 1.2 TB in the table either way.
#
#   ONETRC_ROWS=10000000000    a hundredth of the challenge, in about two hours
#   ONETRC_CHUNK=1000000000    rows per INSERT
#   ONETRC_FORCE_GENERATE=1    generate even if credentials are present
#
# Safe to interrupt and safe to re-run: the generator tops up to the target rather than starting
# over, so an interrupted run costs the chunk it was in the middle of and nothing else.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse
create_tables
trc_load_stations one_trillion_row_challenge_stations "$DATASET_DIR/stations.tsv"

if trc_import_ready && [ "${ONETRC_FORCE_GENERATE:-0}" != 1 ]; then
    log "AWS credentials found: importing Coiled's published copy"
    trc_import one_trillion_row_challenge
else
    trc_import_ready || log "no AWS credentials: generating from the published distribution instead"
    trc_generate one_trillion_row_challenge one_trillion_row_challenge_stations "$ONETRC_ROWS" "$ONETRC_CHUNK"
fi
log "done: $(table_rows one_trillion_row_challenge) rows"
