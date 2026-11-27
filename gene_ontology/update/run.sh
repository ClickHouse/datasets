#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 7 3 * *
# timeout: 3h
# The GO Consortium releases monthly. Both tables are reloaded whole (~400 MB) on the 3rd.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl pigz
create_tables

go_load_terms
go_load_annotations
