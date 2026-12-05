#!/usr/bin/env bash
# runner: inline
# mode: daemon
# Runs the Docker Hub collector (../collect.py) and inserts what it writes.
#
# The collector polls Docker Hub's search sorted by update time, reads the tags and layers of what
# was just pushed, and backfills namespaces and their tags with what is left of the budget. It
# keeps its memory in $STATE_DIR/collector and writes JSONEachRow files to $WORK_DIR/spool,
# rotated every DOCKER_HUB_SPOOL_SECONDS (default 300). This loop inserts each finished file and
# deletes it only when the insert succeeded; every table is a ReplacingMergeTree keyed so that a
# file inserted twice changes nothing.
#
# The collector runs as a child with the lock descriptor closed, and exits by itself when this
# script goes away, so a cron restart never finds an orphan writing files nobody inserts.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
ensure_prereqs clickhouse python3
create_tables

COLLECTOR_STATE="$STATE_DIR/collector"
SPOOL="$WORK_DIR/spool"
mkdir -p "$COLLECTOR_STATE" "$SPOOL"

# A file that fails stays for the next round, and the others go on: one bad file must not hold up
# every table behind it. Returns 1 if any failed.
insert_ready() {
    local f table rc=0
    for f in "$SPOOL"/*.ready; do
        [ -e "$f" ] || continue
        table="$(basename "$f")"; table="${table%%.*}"
        if ch --input_format_skip_unknown_fields 0 \
              --query "INSERT INTO \`$DB\`.docker_hub_$table FORMAT JSONEachRow" <"$f"; then
            rm -f "$f"
        elif [ -n "$(find "$f" -mmin +60)" ]; then
            # failing for an hour is not a passing problem; set it aside, where the monitor sees it
            mv "$f" "${f%.ready}.bad"
            warn "could not insert $(basename "$f") for an hour; set aside as .bad"
            rc=1
        else
            warn "could not insert $(basename "$f"); keeping it for the next round"
            rc=1
        fi
    done
    return $rc
}

child=""
stop() {
    local rc=$?
    if [ -n "$child" ] && kill -0 "$child" 2>/dev/null; then
        kill -TERM "$child" 2>/dev/null
        wait "$child" 2>/dev/null
    fi
    insert_ready || true
    [ $rc -eq 0 ] || log "exited with code $rc"
}
trap stop EXIT
trap 'exit 0' TERM INT

started=0
while :; do
    if [ -z "$child" ] || ! kill -0 "$child" 2>/dev/null; then
        if [ -n "$child" ]; then
            wait "$child"; warn "collector exited with code $?; restarting"
            # a collector that dies at once should not hammer Docker Hub
            [ $((SECONDS - started)) -ge 300 ] || sleep 60
        fi
        started=$SECONDS
        # -P: nothing on the import path from the script's directory or the current one.
        python3 -P "$DATASET_DIR/collect.py" "$COLLECTOR_STATE" "$SPOOL" 9>&- &
        child=$!
        log "collector started (pid $child)"
    fi
    insert_ready || sleep 30
    sleep 30 & wait $!
done
