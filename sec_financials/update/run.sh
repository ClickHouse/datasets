#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 10 7 * * 2
# timeout: 12h
# Weekly, and a no-op except four times a year.
#
# The SEC publishes a quarter about a month after it closes, and never revises one: a correction
# arrives as an amended filing inside a later quarter, not as a restatement of an old file. So
# this appends whatever is new and touches nothing that is already there - the one update script
# in this collection with genuinely nothing to reconcile.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl unzip
create_tables

mapfile -t loaded < <(sec_quarters_loaded)
n=0
while read -r q; do
    printf '%s\n' "${loaded[@]}" | grep -qx "$q" && continue
    sec_load_quarter "$q" && n=$((n + 1))
done < <(sec_quarters_available)
log "done: $n new quarter(s), $(table_rows sec_financials) facts in total"
