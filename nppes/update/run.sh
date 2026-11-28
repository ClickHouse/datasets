#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 20 14 * * *
# timeout: 6h
# disk: 5G
# CMS posts a weekly bundle every Monday (covering the week to the Saturday before) and a new
# monthly one in the first ten days of the month. Asking daily costs one page request when nothing
# is new; when the set of files changes - a weekly appears, or the monthly is replaced and the
# old weeklies drop off - the four tables are rebuilt from the monthly bundle plus every weekly
# one after it.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl unzip
create_tables

nppes_run "${NPPES_FORCE:-0}"

log "done: $(table_rows nppes_providers) NPIs"
