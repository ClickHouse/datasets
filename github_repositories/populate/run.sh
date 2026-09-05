#!/usr/bin/env bash
# runner: machine
# cpu: 4
# memory: 16G
# aws-role: fleet
# mode: once
# timeout: 240h
# Coordinator: selects the repositories to fetch (from github_events: at least MIN_STARS stars ever), publishes the
# list of unprocessed ones to R2, and launches fleets of small spot instances (fleet-worker.sh) until the list is
# exhausted. Each worker records its results directly in the writer and terminates itself.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
ensure_prereqs clickhouse aws jq
r2_require
create_tables
MIN_STARS="${GITHUB_REPOS_MIN_STARS:-100}"
FLEET_SIZE="${GITHUB_REPOS_FLEET_SIZE:-100}"
BATCH_SIZE="${GITHUB_REPOS_BATCH_SIZE:-500}"
MAX_ZIP_BYTES="${GITHUB_REPOS_MAX_ZIP_BYTES:-2000000000}"
cd "$WORK_DIR"
sed -e "s|__REGION__|$AWS_REGION|" -e "s|__BATCH_SIZE__|$BATCH_SIZE|" -e "s|__MAX_ZIP_BYTES__|$MAX_ZIP_BYTES|" "$DATASET_DIR/fleet-worker.sh" > user-data.sh

publish_unprocessed() {
    ch_query "SELECT repo_name FROM \`$DB\`.github_events WHERE event_type = 'WatchEvent' GROUP BY repo_name HAVING count() >= $MIN_STARS
              AND repo_name NOT IN (SELECT repo FROM \`$DB\`.github_repositories)
              SETTINGS max_bytes_before_external_group_by = 10000000000" > unprocessed.txt
    r2 cp --no-progress unprocessed.txt "s3://$R2_BUCKET/$(r2_raw_prefix unprocessed.txt)" >/dev/null
    wc -l < unprocessed.txt
}
while :; do
    remaining="$(publish_unprocessed)"
    log "$remaining repositories left to fetch"
    [ "$remaining" -gt 0 ] || break
    running="$("$LIB_DIR/ec2.sh" fleet-count --name datasets-github-repositories)"
    want=$(( (remaining + BATCH_SIZE - 1) / BATCH_SIZE )); [ "$want" -le "$FLEET_SIZE" ] || want="$FLEET_SIZE"
    if [ "$running" -lt "$want" ]; then
        log "launching $(( want - running )) spot workers (running: $running)"
        "$LIB_DIR/ec2.sh" launch-fleet --count $(( want - running )) --type t3.micro --spot --disk 30 --user-data user-data.sh --name datasets-github-repositories >/dev/null
    fi
    sleep 900
done
log "done: $(table_rows github_repositories) repositories, $(table_rows github_repository_files) files"
