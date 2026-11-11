#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 8h
# The whole BLS archive: sixty-six surveys, about 1,700 files, 57 GB of flat text, roughly 850
# million observations of 10 million series.
#
# Idempotent, and resumable at the survey. Every table is replaced whole at the end, and a run
# that dies part way leaves the staging tables and the file cache behind - the next run skips the
# surveys already staged and picks up where it stopped. BLS_RESUME=0 restages everything.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl
bls_run
