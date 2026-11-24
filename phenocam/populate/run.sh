#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 240h
# Loads the whole PhenoCam archive - about 116 million images, 46 terabytes - one camera-month
# at a time, PHENOCAM_JOBS at once. Days or more of transfer; resumable at the image, because
# what is pending is worked out from the table on every run (see lib.sh).
#
#   populate/run.sh                                            the whole job
#   populate/run.sh --unit <site> <ir> <YYYY-MM> <dd,dd,...>   one camera-month (what xargs runs)
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3

if [ "${1:-}" = --unit ]; then
    shift
    phenocam_load_unit "$@"
    exit
fi
create_tables
phenocam_run
