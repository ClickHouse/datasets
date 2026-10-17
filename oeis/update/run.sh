#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 30 6 * * *
# timeout: 6h
# Daily. The OEIS gains a few hundred sequences a week and edits thousands of existing entries -
# a term extended, a formula added, a name corrected - so the whole export is simply reloaded.
#
# 207 MB and a few minutes is cheaper than working out what changed in 400,000 files, and the
# export carries no change log that would let us.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
exec "$DATASET_DIR/populate/run.sh"
