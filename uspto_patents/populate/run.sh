#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 120h
# disk: 30G
# Every table of every PatentsView product on the USPTO Open Data Portal - granted patents since
# 1976, pre-grant publications since 2001, their claims and full text - and the Patent Assignment
# Dataset: ~235 GB of zips, ~1 TB of TSV, on the order of two billion rows. Days.
#
# Needs USPTO_API_KEY in config.env (see lib.sh). The same code path as the weekly update: a table
# is rebuilt only when its source files changed, so this is also how an interrupted load resumes.
#
#   USPTO_ONLY='^uspto_patents_g_patent$'   one table, for a smoke test
#   USPTO_JOBS=2                            tables at once (default 1)
#
# The local disk holds one zip at a time per job - the largest, a year of pre-grant detailed
# descriptions, is ~6 GB - and nothing is unpacked: every read streams out of the zip.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

if [ "${1:-}" = "--unit" ]; then
    uspto_load_table "$2" "$3"
    exit $?
fi

ensure_prereqs clickhouse curl unzip python3
create_tables

uspto_run

log "done: $(ch_query "SELECT count() FROM (SELECT table_name FROM \`$DB\`.uspto_patents_builds GROUP BY table_name)") tables built"
