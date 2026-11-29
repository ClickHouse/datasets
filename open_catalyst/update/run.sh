#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 45 5 4 * *
# timeout: 72h
# OC20 (2021), OC22 (2022) and ODAC23 (2023-24) are finished releases; ODAC23 is formally
# superseded by ODAC25. Monthly, this checks every loaded archive's size and date against the
# server - a change fails loudly, because a re-release needs its old rows deleted by hand - then
# reloads the small mapping table and runs the populate job, which finishes any archive not yet
# complete and touches nothing that is.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
oc_prereqs
ensure_prereqs jq
create_tables
oc_check_release
SCRIPT_PATH="$DATASET_DIR/populate/run.sh" oc_run
