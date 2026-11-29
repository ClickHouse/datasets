#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 30 5 3 * *
# timeout: 24h
# OMat24 is a static release (train 2024-10-18, corrected validation 2024-12-20). Monthly, this
# checks the hub README for tarballs the loader does not know - which fails loudly, because a new
# release needs a person to decide how it relates to this one - and then runs the same job as
# populate, which finishes any tarball not yet complete and reloads nothing that is. A tarball
# whose size has changed on the server counts as not complete; its old rows have to be deleted by
# hand first (the run would otherwise stop on the row count rather than duplicate silently).
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
omat24_prereqs
create_tables
omat24_check_release
SCRIPT_PATH="$DATASET_DIR/populate/run.sh" omat24_run
