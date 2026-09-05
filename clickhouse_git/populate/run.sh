#!/usr/bin/env bash
# runner: machine
# cpu: 8
# memory: 32G
# disk: 200G
# mode: once
# timeout: 72h
# Clones the repository, imports the full history and computes daily file statistics since 2008 (resumable).
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse git scc
create_tables
git_prepare
[ "$(table_rows clickhouse_commits)" != 0 ] || git_import_all
d="$(ch_query "SELECT toDate(max(time)) + 1 FROM \`$DB\`.clickhouse_files")"
[ "$d" != "1970-01-02" ] || d="2008-12-01"
while [ "$d" \< "$(today_utc)" ]; do
    scc_snapshot "$d"
    [ "$(sql_scalar "toDayOfMonth(toDate('$d'))")" = 1 ] && log "file statistics done through $d"
    d="$(date_add "$d" '1 DAY')"
done
git checkout -q master
log "done"
