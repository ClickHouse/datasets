#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 6 * * 1
# timeout: 12h
# The FEC amends filings continuously, so an update is the populate: rebuild each table from
# every cycle. 23 GB weekly is cheap next to getting the current cycle wrong for two years.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl unzip python3
create_tables
fec_load
log "done: $(table_rows fec_individual_contributions) individual contributions"
