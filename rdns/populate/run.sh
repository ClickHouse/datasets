#!/usr/bin/env bash
# runner: machine
# cpu: 32
# memory: 64G
# disk: 100G
# mode: once
# timeout: 720h
# A full scan of the public IPv4 space (about 3.7 billion PTR lookups). Resumable: continues from the last /16 of the current scan.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl parallel
create_tables
cd "$WORK_DIR"
ulimit -n 262144 2>/dev/null || true
t="$(ch_query "SELECT max(time) FROM \`$DB\`.rdns")"
[ "$t" != "1970-01-01 00:00:00" ] || { t="$(sql_scalar "toStartOfDay(now())")"; }
log "scan time $t"
scan_all "$t"
log "scan complete: $(table_rows rdns) rows"
