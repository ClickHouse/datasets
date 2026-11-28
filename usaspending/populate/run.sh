#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 96h
# disk: 20G
# Every federal contract and assistance transaction since FY2001: the newest generation of
# USAspending's award data archive (FY2007 onwards, 42 zips, 48 GB, 365 GB of CSV) plus custom
# downloads of FY2001-2006 generated through USAspending's bulk_download API. About 250 million
# rows into two tables.
#
# The same code path as the daily update. Resumable: each fiscal year is recorded in
# usaspending_files as it reaches the build table, and a rerun carries on from the first year
# that is not.
#
#   USASPENDING_KINDS=contracts     one table only
#   USASPENDING_JOBS=2              both tables at once
#   USASPENDING_FIRST_FY=2026       a smoke test: stage only the last years and stop before the
#                                   swap (the build table is left for inspection)
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl unzip python3
create_tables

usaspending_run "${USASPENDING_FORCE:-0}"

log "done: $(table_rows usaspending_contracts) contract and $(table_rows usaspending_assistance) assistance transactions"
