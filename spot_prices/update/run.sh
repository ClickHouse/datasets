#!/usr/bin/env bash
# runner: inline
# aws-role: worker
# mode: cron
# schedule: */5 * * * *
# timeout: 30m
# Fetches prices published since the latest timestamp in the table, and once a day fills any
# hole in the AWS event feed from the Cloud mirror (spot_import_cloud in lib.sh).
#
# Only the event feed is live. The archive half of this table stops in 2024 and is imported once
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

# Then whatever our own collector missed and the Cloud mirror has - see spot_import_cloud. After
# our fetch on purpose: the mirror only fills silences, so our own events must land first.
#
# Once a day, not every five minutes. The scan reads our whole event timeline, and the mirror is
# a Cloud service that idles when nobody asks it anything; polling it every five minutes would
# keep it awake around the clock for data that arrives at the pace of a day. A plan left
# unfinished by the 30-minute timeout resumes on the very next run regardless.
cloud_dir="$STATE_DIR/cloud"
if [ -s "$cloud_dir/plan" ] || [ -z "$(find "$cloud_dir/last-run" -mmin -"${SPOT_CLOUD_EVERY_MIN:-1440}" 2>/dev/null)" ]; then
    spot_import_cloud || warn "the Cloud mirror import did not finish; the next run resumes it"
fi
