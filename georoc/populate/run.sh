#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 48h
# Every GEOROC precompiled file DIGIS publishes on GRO.data (the twelve compilations in lib.sh),
# rebuilt into staging and swapped in whole. Interrupted, it resumes: downloads are cached by MD5
# and staged files are skipped. See lib.sh and the README for timings - GRO.data sets the pace.
#
#   GEOROC_JOBS=2                    files in flight
#   GEOROC_DOIS="doi:10.25625/..."   only these compilations - smoke tests; never swaps
#   GEOROC_FILES="a.csv b.csv"       only these files - smoke tests; never swaps
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

if [ "${1:-}" = "--unit" ]; then
    georoc_load_file "$2"
    exit $?
fi

ensure_prereqs clickhouse curl python3
create_tables
georoc_reload
