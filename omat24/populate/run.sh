#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 72h
# Loads all of OMat24 and sAlex: 24 tarballs, 206 GB of gzip, about 112 million rows, OMAT24_JOBS
# tarballs at a time (default 2). Resumable at the LMDB file inside a tarball - rerun after any
# failure and it carries on - see lib.sh.
#
#   populate/run.sh                                      everything
#   populate/run.sh --unit <split> <subset> <path> <rows>  one tarball (what xargs runs)
#
# Smoke tests: OMAT24_ONLY=rattled-300-subsampled OMAT24_SPLIT_ONLY=val [OMAT24_MAX_FILES=1]
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
omat24_prereqs

if [ "${1:-}" = --unit ]; then
    shift
    omat24_load_archive "$@"
    exit
fi

create_tables
omat24_run
