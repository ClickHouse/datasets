#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 30 6 * * *
# timeout: 8h
# Repology generates the dump at 04:00 UTC and finishes writing it about ten minutes later; this
# runs two hours after that, which is slack enough for a slow morning and still puts the day's
# data in before anyone in Europe looks at it.
#
# Every table is replaced. There is no append: the dump is a snapshot, and the rows Repology
# dropped overnight - an orphaned project, a link nothing references any more - have to go.
# A run that finds the dump it already loaded exits without downloading it.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl zstd python3
create_tables

repology_run

log "done: $(table_rows repology_packages) packages, $(table_rows repology_projects) projects"
