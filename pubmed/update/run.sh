#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 40 6 * * *
# timeout: 12h
# Daily. NCBI publishes one update file a day, carrying new citations, revisions of existing
# ones and withdrawals; the ledger decides what is new, so a day missed is picked up later.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

if [ "${1:-}" = "--unit" ]; then pubmed_load_file "$2" "$3"; exit $?; fi

ensure_prereqs clickhouse curl wget python3
create_tables
cd "$WORK_DIR"
# The baseline is checked too, and normally finds nothing. It matters once a year: NCBI cuts a
# new baseline each December and renumbers from n0001, at which point every file is new again.
pubmed_backfill baseline
pubmed_backfill updatefiles
log "done: $(printf "%'d" "$(table_rows pubmed)") citations"
