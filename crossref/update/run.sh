#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 5 * * *
# timeout: 12h
# Crossref reindexes a work whenever the publisher redeposits it, so the incremental unit is the index
# date, not the publication date: yesterday's `from-index-date` window brings both newly registered
# DOIs and corrections to old ones. A trailing few days covers a run that was skipped, and costs only
# the fetch - ReplacingMergeTree on `indexed` collapses what is already here.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables
from="$(sql_scalar "today() - INTERVAL ${CROSSREF_WINDOW_DAYS:-3} DAY")"
until="$(sql_scalar "today()")"
log "reindexed $from .. $until"
rm -rf "$WORK_DIR/json"
python3 "$DATASET_DIR/populate/crossref_fetch.py" "$WORK_DIR/json" "$from" "$until" \
    --field index --by day --jobs "${CROSSREF_JOBS:-4}"
for f in "$WORK_DIR"/json/*.jsonl; do
    log "loading $(basename "$f")"
    crossref_load crossref_works crossref_references "$f"
done
# A window the API would not finish serving is loaded as far as it got and said so here. The
# next run's window overlaps this one by two days, so it is retried rather than lost - but if
# this keeps appearing, the reindex volume has outgrown a three-day window and CROSSREF_WINDOW_DAYS
# or the schedule needs to change.
for m in "$WORK_DIR"/json/*.partial; do
    [ -e "$m" ] || break
    warn "$(basename "$m" .partial): incomplete - $(cat "$m")"
done
log "done: $(table_rows crossref_works) works, latest index $(ch_query "SELECT max(indexed) FROM \`$DB\`.crossref_works")"
