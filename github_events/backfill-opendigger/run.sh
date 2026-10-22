#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 240h
# Tops up the hours that were loaded from GH Archive alone because OpenDigger could not be
# fetched in time, oldest first.
#
# THIS IS A LONG, SLOW, POLITE JOB AND IT IS MEANT TO BE. OpenDigger serves from one machine
# capped at 5 Mbit/s for all its users and measured 2.7-3.3 KB/s from here; an hourly file is a
# few hundred megabytes. One connection, one file at a time, and it will take as long as it takes.
# Stop it whenever you like - every hour it finishes is committed and recorded, and the next run
# resumes from the ledger.
#
# AN HOUR IS REDONE, NOT ADDED TO. The parts the original gharchive-only insert created are
# removed by name (drop_parts_of, from the query id in the ledger) and the hour is re-inserted
# from both archives. Appending the OpenDigger rows instead would need the table's existing ids
# for that hour, and github_events is sorted by event type and repository - there is no cheap way
# to read one hour back out of seven billion rows.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse aws curl
cd "$WORK_DIR"

pending="$(ch_query "SELECT file_time FROM \`$DB\`.github_events_hours FINAL
                     WHERE opendigger_pending = 1 AND file_time >= toDateTime('$GHE_OD_FROM')
                     ORDER BY file_time FORMAT TSV")"
[ -n "$pending" ] || { log "no hours are waiting for OpenDigger"; exit 0; }
log "$(printf '%s\n' "$pending" | wc -l) hour(s) to top up"

printf '%s\n' "$pending" | while IFS= read -r t; do
    [ -n "$t" ] || continue
    old_qid="$(ch_query "SELECT insert_query_id FROM \`$DB\`.github_events_hours FINAL WHERE file_time = toDateTime('$t')")"
    # Remove the single-sourced version first: a failure after this leaves the hour missing, which
    # the monitor's ledger-versus-table check sees, rather than doubled, which it would not.
    if [ -n "$old_qid" ]; then
        drop_parts_of github_events "$old_qid" || { warn "$t: could not undo the previous insert; leaving it alone"; continue; }
    fi
    # No DELETE: github_events_hours is a ReplacingMergeTree keyed on file_time, so the new
    # ledger row ghe_load_hour writes supersedes the old one. A mutation here would rewrite parts
    # on an object-storage disk for one row.
    ghe_load_hour "$t" || warn "$t: still not loadable"
done
