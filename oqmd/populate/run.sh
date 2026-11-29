#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 8h
# The whole of the newest OQMD release: the 21 GB MySQL dump downloaded (~12 min), split into
# per-table files (~13 min), sixteen tables loaded through ClickHouse's MySQLDump input format and the
# oqmd table built from them. Needs about 25 GB of local disk while it runs. Rerunnable: a
# downloaded dump and a finished split are reused.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl wget pigz zstd python3
create_tables

oqmd_run "${OQMD_FORCE:-0}"
