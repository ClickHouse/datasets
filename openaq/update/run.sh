#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 30 9 * * *
# timeout: 12h
# The same cycle as populate: refresh the location and licence metadata, list the archive, and
# load every file that is new or was patched since it was loaded. OpenAQ writes a day's file 72
# hours after the day ends, in the location's time zone, and its uploads land around 07:00 UTC.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

if [ "${1:-}" = "--batch" ]; then
    openaq_load_batch "$2"
    exit $?
fi

ensure_prereqs clickhouse curl
create_tables
openaq_sync "$SCRIPT_PATH"
