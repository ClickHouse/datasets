#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 40 3 * * 6
# timeout: 96h
# Weekly. Finds the newest release in Microsoft's README and picks up any file its index lists
# that is not in the ledger yet, which is normally nothing. A new release fails the run with the
# command that moves to it, rather than starting a day-long reload unasked; see lib.sh.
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
