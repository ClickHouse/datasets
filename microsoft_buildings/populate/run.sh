#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 96h
# Microsoft's global building footprints: ~30,000 files, ~115 GB compressed, ~1.4 billion
# buildings. Days of work, resumable at file granularity - the ledger records whole files and a
# failed file undoes its own parts. A new release is built beside the current one; see lib.sh.
#
#   MSB_JOBS=2                   files in flight (default 2)
#   MSB_ONLY=Japan,Germany       only these regions
#   MSB_LIMIT=50                 stop after this many files (for a first look)
#   MSB_UPGRADE=1                move to a new release: build it beside the current one, swap it in
#   MSB_INDEX=<url>              use this dataset-links.csv instead of finding the newest in the README
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

if [ "${1:-}" = "--unit" ]; then
    msb_load_file "$2" "$3" "$4"
    exit $?
fi

msb_run "$DATASET_DIR/populate/run.sh"
