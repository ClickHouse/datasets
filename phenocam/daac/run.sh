#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 480h
# The 2000-2023 backlog from NASA's ORNL DAAC copy of the archive rather than from PhenoCam's own
# server: one tar.gz per site-month, about 18 TB for what the table lacked on 2026-12-04 (see
# lib.sh). Resumable at the bundle. No cron: the DAAC collection is a fixed snapshot, and
# everything after it - and every late upload - is the PhenoCam path's, in update.
#
# Its own lock, not populate's: a different source, and the daily update must not wait days
# behind it. The two never load the same site-month - update skips what is NASA's until
# daac_done.tsv says it is in - and both insert only names the table lacks.
#
#   daac/run.sh                                                  the whole job
#   daac/run.sh --unit <site> <YYYY-MM> <bytes> <sha256> <url>   one bundle (what xargs runs)
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3

if [ "${1:-}" = --unit ]; then
    shift
    phenocam_daac_unit "$@"
    exit
fi
create_tables
phenocam_daac_run
