#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 6h
# disk: 10G
# ICEWS (1995-2023, 43 files, 1.6 GB to download, 20.4 M events) and POLECAT (2018-2024, 7 files,
# 1.2 GB, 2.2 M events) from Harvard Dataverse, each rebuilt whole through a staging table. The
# same code path as the monthly update, forced.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables

icews_build polecat_events "$POLECAT_DOI" 1
icews_build icews_events "$ICEWS_DOI" 1

log "done: $(table_rows icews_events) ICEWS events, $(table_rows polecat_events) POLECAT events"
