#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 24h
# disk: 10G
# Every location of the Stanford Open Policing Project: 89 zipped CSVs from the Stanford Digital
# Repository, 4.8 GB to download and 40 GB to read, about 230 million stops. One location at a
# time, each staged, checked against an independent count and moved in; resumable from the
# ledger. OP_ONLY=<location>[,<location>] narrows it for a smoke test.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables

op_run

log "done: $(table_rows open_policing_stops) stops from $(ch_query "SELECT count() FROM \`$DB\`.open_policing_files") locations"
