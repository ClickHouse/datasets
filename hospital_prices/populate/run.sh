#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 72h
# disk: 300G
# The first crawl: every hospital website we know of asked for its cms-hpt.txt, and every file it
# lists downloaded and loaded - about 5,000 files and a terabyte or more on 2026-11-27. The same code path
# as the monthly update; resumable at the file (see lib.sh), so it can be stopped and rerun.
#
#   populate/run.sh                 the whole run
#   populate/run.sh --host <host>   the files of one host (what xargs runs)
#
# HP_LIMIT=<n> loads only the first n files, for a smoke test.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3 zstd

if [ "${1:-}" = --host ]; then
    hp_load_host "$2"
    exit
fi
create_tables
hp_run "$SCRIPT_PATH"
