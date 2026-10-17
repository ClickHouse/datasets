#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 50 7 * * *
# timeout: 6h
# Daily. The current year's demand CSV is republished as it grows, and the generation mix is one
# file that is rewritten whole, so both are simply reloaded - 3 MB and 63 MB respectively, which
# is cheaper than working out what changed.
#
# Past years are not touched. NESO does restate settlement data, and when that matters the fix is
# `NESO_REDO=1 NESO_FROM_YEAR=<y> populate/run.sh` rather than a nightly refetch of a quarter
# century of files.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
export NESO_FROM_YEAR="$(date -u +%Y)"
exec "$DATASET_DIR/populate/run.sh"
