#!/usr/bin/env bash
# runner: inline
# aws-role: worker
# mode: cron
# schedule: */5 * * * *
# timeout: 30m
# Fetches prices published since the latest timestamp in the table.
#
# ONLY THE EVENT FEED IS LIVE. The archive half of this table stops in 2024 and is imported once
# by populate; this keeps the AWS price-change events current. max(time) is therefore taken over
# the aws-api rows alone - the SpotLake snapshots would otherwise set the cursor to wherever
# their archive happened to end.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse aws jq
create_tables
cd "$WORK_DIR"
last="$(ch_query "SELECT max(time) FROM \`$DB\`.spot_prices WHERE source = 'aws-api'")"
[ "$last" != "1970-01-01 00:00:00" ] || last="$(sql_scalar "now() - INTERVAL 1 DAY")"
spot_fetch "$(sql_scalar "formatDateTime(toDateTime('$last'), '%FT%TZ', 'UTC')")" "$(sql_scalar "formatDateTime(now(), '%FT%TZ', 'UTC')")"
