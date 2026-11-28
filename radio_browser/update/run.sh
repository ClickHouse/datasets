#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 23 */6 * * *
# timeout: 3h
# Every six hours, because of the clicks: the server deletes a click 24 hours after it happens, so a
# daily run that slipped by an hour would lose that hour for good, and four runs a day means three
# can fail before anything is lost. The rest is daily inside the same run - the station snapshot and
# the checks are skipped once today's are in, and a backup file is loaded once - so the extra runs
# cost a few clicks pages each (about 60,000 clicks in six hours, seven requests) and a listing.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables
rb_run
