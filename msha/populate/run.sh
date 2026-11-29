#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 6h
# Everything MSHA publishes: twenty zips, 620 MB, about 18 million rows. Each data set is checked
# against layouts.tsv, loaded into a staging table and swapped in whole; a set whose zip is already
# in the ledger is skipped, so re-running after a failure resumes where it stopped. Expect well under
# an hour, most of it Violations and AssessedViolations (1.4 and 1.3 GB unpacked).
#
#   MSHA_TABLES="mines accidents"   only these tables (smoke tests only)
#   MSHA_FORCE=1                    reload a zip the ledger already has
#   MSHA_CHECK_ONLY=1               download, parse and type-check every set, load nothing
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl wget unzip
create_tables
msha_load_all
log "done: $(table_rows msha_mines) mines, $(table_rows msha_violations) violations, $(table_rows msha_accidents) accidents"
