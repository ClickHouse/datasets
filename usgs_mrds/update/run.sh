#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 50 5 3 * *
# timeout: 3h
# Monthly. These databases change rarely or never - MRDS stopped systematic updates in 2011 and
# the newest compilation is from 2016 - so the check is a HEAD per download (73 of them) against
# the sizes, Last-Modified and ETags the last load recorded, and a full reload only when one has
# moved or the list of USMIN state downloads has changed.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse python3 curl unzip
create_tables
if [ "${MR_FORCE:-0}" != 1 ] && ! mr_changed; then
    log "every download is as last loaded; nothing to do"
    exit 0
fi
mr_run
log "done: $(table_rows usgs_mrds) MRDS sites, $(table_rows usgs_mrdata_records) records"
