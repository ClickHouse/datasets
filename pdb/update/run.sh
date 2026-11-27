#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 6 * * 0
# timeout: 2h
# wwPDB releases new entries every Wednesday and rebuilds the derived files by the weekend.
# Sundays, both tables are reloaded whole (about 130 MB).
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl pigz
create_tables

pdb_run
