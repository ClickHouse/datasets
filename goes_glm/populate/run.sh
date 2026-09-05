#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 240h
# Loads hour by hour from GLM_FROM (default: 2024-01-01) to now, resuming from max(timestamp) in the table.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3 pip
pip_install netCDF4 numpy
create_tables
cd "$WORK_DIR"
t="$(ch_query "SELECT if(count() = 0, toDateTime('${GLM_FROM:-2024-01-01} 00:00:00'), toStartOfHour(max(timestamp)) + INTERVAL 1 HOUR) FROM \`$DB\`.glm_lightning")"
while [ "$(sql_scalar "toDateTime('$t') < now() - INTERVAL 2 HOUR")" = 1 ]; do
    d="${t:0:10}"; hh="${t:11:2}"
    glm_load_hour "$d" "$hh" || warn "no granules for $t"
    [ "$hh" != 00 ] || log "loaded through $d"
    t="$(sql_scalar "toDateTime('$t') + INTERVAL 1 HOUR")"
done
