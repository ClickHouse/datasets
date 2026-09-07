#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 9 * * *
# timeout: 6h
# The city revises reports after the fact - a resolution changes, a report is reclassified - so both
# halves are reloaded rather than appended. Together they are under 400 MB.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse aws wget curl
create_tables
s="$(create_staging sfpd_incidents)"
sfpd_load "$s"
replace_from_staging sfpd_incidents "$s"
log "done: $(table_rows sfpd_incidents) incidents through $(ch_query "SELECT toDate(max(time)) FROM \`$DB\`.sfpd_incidents")"
