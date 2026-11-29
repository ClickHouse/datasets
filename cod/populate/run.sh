#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 48h
# The whole COD tree (535,257 CIF files, 118.4 GB on 2026-11-29) over rsync, parsed into a staging
# table and swapped in. The transfer is the slow part: one rsync stream ran at ~3.5 MB/s on
# 2026-11-29, so ~5-9 h at COD_JOBS=2. Resumable - rerun after a failure and finished
# directories are kept.
#
#   run.sh                        the full build
#   run.sh --unit <build> <D/DD>  one directory (internal: the parent runs these through xargs)
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

if [ "${1:-}" = --unit ]; then
    cod_unit "$2" "$3"
    exit
fi

ensure_prereqs clickhouse rsync python3
create_tables
cod_build_full
