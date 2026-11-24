#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 40 7 * * *
# timeout: 20h
# The day's new images, and any late uploads to older days: the same job as populate, which
# loads exactly the site-days where the archive's count is ahead of the table's. Shares
# populate's lock, so while the backfill runs this exits at once.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables
phenocam_run
