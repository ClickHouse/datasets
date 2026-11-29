#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 240h
# Loads OC20, OC22 and ODAC23: the mapping pickles into open_catalyst_systems, then 16 release
# archives (774 GB compressed, 3.6 TB of text, an estimated 400 million frames) into
# open_catalyst_frames, OC_JOBS archives at a time (default 2) with OC_PROCS parsers each
# (default 4). Resumable at the member inside an archive - rerun after any failure - see lib.sh.
#
#   populate/run.sh                                                        everything
#   populate/run.sh --unit <project> <source> <split> <kind> <comp> <path>   one archive (what xargs runs)
#
# Smoke tests: OC_ONLY=s2ef_val_id OC_MAX_MEMBERS=2, or OC_ONLY=systems
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
oc_prereqs
ensure_prereqs jq

if [ "${1:-}" = --unit ]; then
    shift
    oc_load_archive "$@"
    exit
fi

create_tables
oc_run
