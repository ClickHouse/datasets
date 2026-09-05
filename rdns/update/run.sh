#!/usr/bin/env bash
# runner: machine
# cpu: 32
# memory: 64G
# disk: 100G
# mode: cron
# schedule: 0 0 1 */6 *
# timeout: 720h
# Starts a new full scan twice a year (a scan takes several weeks); each scan is a new `time` value.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl parallel
create_tables
cd "$WORK_DIR"
ulimit -n 262144 2>/dev/null || true
last="$(ch_query "SELECT max(time) FROM \`$DB\`.rdns")"
complete="$(ch_query "SELECT count() > 3000000000 FROM \`$DB\`.rdns WHERE time = toDateTime('$last')")"
if [ "$complete" = 1 ]; then t="$(sql_scalar "toStartOfDay(now())")"; log "starting a new scan $t"; else t="$last"; log "resuming scan $t"; fi
scan_all "$t"
