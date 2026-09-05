#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 10 * * * *
# timeout: 3h
# Loads the hours published since max(timestamp) (granules appear within minutes).
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3 pip
pip_install netCDF4 numpy
create_tables
cd "$WORK_DIR"
t="$(ch_query "SELECT toStartOfHour(max(timestamp)) + INTERVAL 1 HOUR FROM \`$DB\`.glm_lightning")"
[ "$t" != "1970-01-01 01:00:00" ] || die "table is empty; run populate first"
while [ "$(sql_scalar "toDateTime('$t') < now() - INTERVAL 1 HOUR")" = 1 ]; do
    glm_load_hour "${t:0:10}" "${t:11:2}" || warn "no granules for $t"
    t="$(sql_scalar "toDateTime('$t') + INTERVAL 1 HOUR")"
done
