#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 10d
# Copies every day we have fewer rows of than the source, newest first, in units of up to CI_UNIT_ROWS rows. Run it again to continue.
#
# `touch .state/clickhouse_ci/stop` ends the run after the units in flight; remove the file to run again.
# CI_ONLY=<YYYY-MM-DD> copies one day.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse
cloud_require
create_tables
ci_prepare || die "could not prepare"

if [ -n "${CI_ONLY:-}" ]; then
    a="$(date -u -d "$CI_ONLY" +%s)"
    ci_sync "$a" $(( a + 86400 )) || die "$CI_ONLY failed"
    exit 0
fi

# Today is the update's.
today="$(date -u -d 00:00 +%s)"
for round in 1 2; do
    ci_short_days > "$WORK_DIR/short" || die "could not compare the days"
    awk -F'\t' -v t="$today" '$1 < t' "$WORK_DIR/short" | ci_units "${CI_UNIT_ROWS:-60000000}" | sort -rn > "$WORK_DIR/units"
    [ -s "$WORK_DIR/units" ] || break
    log "round $round: $(wc -l < "$WORK_DIR/units") units"
    failed="$WORK_DIR/failed"; : > "$failed"
    while IFS=$'\t' read -r a b <&3; do
        while [ "$(jobs -rp | wc -l)" -ge "${CI_PARALLEL:-3}" ]; do wait -n || true; done
        [ ! -e "$STATE_DIR/stop" ] || { log "stop file present; finishing the units in flight"; wait; exit 0; }
        # Units that keep failing are an outage or a bug, and either way not a reason to try the rest.
        [ "$(wc -l < "$failed")" -lt 5 ] || { wait; die "too many units failed; see above"; }
        ( ci_sync_retrying "$a" "$b" || echo "$a" >> "$failed" ) </dev/null &
    done 3< "$WORK_DIR/units"
    wait
    [ ! -s "$failed" ] || die "$(wc -l < "$failed") units failed; run it again to continue"
done
state_set populated "$(date -u +%F)"
state_set days_checked "$(date -u +%s)"
log "done: $(ch_query "SELECT formatReadableQuantity(count()) FROM $CI_T") rows"
