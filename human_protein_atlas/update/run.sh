#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 9 * * 1
# timeout: 4h
# The Atlas releases about once a year. Weekly, one HEAD on proteinatlas.json.gz; a full reload when
# its Last-Modified moves.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl unzip pigz
create_tables

hpa_run
