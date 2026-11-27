#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 3 * * 3
# timeout: 24h
# RNAcentral releases a few times a year. Weekly, one request for the release notes; a reload only
# when the release number has moved on.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl pigz
create_tables

rc_notes
rc_load_xrefs
rc_load_sequences
