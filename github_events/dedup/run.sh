#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 48h
# Deletes archive rows whose event the collector already has under another hour.
#
#     lib/run.sh github_events dedup --local
#
# An archive (Open Digger, GH Archive) files an event under the hour it collected it; the
# collector files it under the hour it was created. GitHub's feed carries many delayed events,
# and until 2026-12-23 the archive's anti-join looked only at its own hour, so every delayed event
# both sources had was inserted twice: 75% of Open Digger's 2026-12-21 12:00 rows, an estimated
# 100-200 million rows from 2026-11-20, when the collector took over most of the stream. The
# insert now checks the recent-ids table (ghe_archive_insert); this removes what went in before.
#
# The collector's copy is the one kept - the archive never overwrites the firehose, everywhere
# else in this dataset - so only rows with source opendigger or gharchive are deleted, and only
# when the same id is a firehose row. Archive rows since GHE_DEDUP_FROM (2026-11-01) are checked
# against firehose rows from thirty days before that.
#
# How, given the sizes. Reading those columns from R2 runs at about 15 million rows a minute, and
# file_time is not in the sort key, so it is read once: ids and a firehose flag go into a local
# table ordered by id, the duplicates are found there by an in-order GROUP BY, and they go into a
# Set table - held in memory once, not rebuilt for each part the mutation touches. The delete is
# one mutation against it. persistent = 0: a restart that empties the set makes the mutation
# delete less, never more; run again to finish.
#
# ALTER TABLE ... DELETE and not DELETE FROM, as in purge: the table has a projection, which a
# lightweight delete refuses by default, and a mutation leaves no masked rows in the published
# parts. It rewrites every part that holds a duplicate - most of the parts written since
# November - so it takes hours. Idempotent: with nothing left to delete it stops after the scan.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse

from="${GHE_DEDUP_FROM:-2026-11-01 00:00:00}"
scan="\`$GHE_WORK_DB\`.dedup_scan"
dups="\`$GHE_WORK_DB\`.dedup_ids"
archive="source IN ('opendigger', 'gharchive') AND file_time >= toDateTime('$from') AND id > 0"

ch_query "CREATE DATABASE IF NOT EXISTS \`$GHE_WORK_DB\`"
ch_query "DROP TABLE IF EXISTS $scan"
ch_query "DROP TABLE IF EXISTS $dups"
ch_query "CREATE TABLE $scan (id UInt64, firehose UInt8) ENGINE = MergeTree ORDER BY id
          SETTINGS storage_policy = 'default'"
ch_query "CREATE TABLE $dups (id UInt64) ENGINE = Set SETTINGS persistent = 0"
cleanup() { ch_query "DROP TABLE IF EXISTS $scan" || true; ch_query "DROP TABLE IF EXISTS $dups" || true; }
trap cleanup EXIT

log "reading the ids since 30 days before $from"
ch_query "INSERT INTO $scan
    SELECT id, source = 'firehose' FROM \`$DB\`.github_events
    WHERE id > 0 AND file_time >= toDateTime('$from') - INTERVAL 30 DAY
      AND (source = 'firehose' OR ($archive))
    SETTINGS max_execution_time = 0" \
    || die "the scan failed; nothing has been deleted"
log "$(printf "%'d" "$(ch_query "SELECT count() FROM $scan")") ids read"

ch_query "INSERT INTO $dups
    SELECT id FROM $scan GROUP BY id HAVING max(firehose) = 1 AND min(firehose) = 0
    SETTINGS optimize_aggregation_in_order = 1, max_execution_time = 0" \
    || die "collecting the duplicate ids failed; nothing has been deleted"
before="$(ch_query "SELECT count() FROM $scan WHERE firehose = 0 AND id IN $dups")"
log "$(printf "%'d" "${before:-0}") archive row(s) since $from duplicate a firehose row"
[ "${before:-0}" -gt 0 ] || { log "nothing to delete"; exit 0; }

# The mutation would never start without this (see purge): the merge pool is nearly always busy,
# and at the default of 20 free slots a mutation waits for ever without an error.
SETTING=number_of_free_entries_in_pool_to_execute_mutation
touched=0
if ! ch_query "SHOW CREATE TABLE \`$DB\`.github_events" | grep -q "$SETTING"; then
    ch_query "ALTER TABLE \`$DB\`.github_events MODIFY SETTING $SETTING = 0"
    touched=1
fi
reset_setting() {
    [ "$touched" = 1 ] || return 0
    ch_query "ALTER TABLE \`$DB\`.github_events RESET SETTING $SETTING" \
        || warn "could not reset $SETTING on github_events; reset it by hand"
    touched=0
}
trap 'reset_setting; cleanup' EXIT

log "deleting them"
ch_query "ALTER TABLE \`$DB\`.github_events DELETE WHERE $archive AND id IN $dups
          SETTINGS mutations_sync = 2, max_execution_time = 0" \
    || die "the delete failed; see system.mutations for github_events"
reset_setting

after="$(ch_query "SELECT count() FROM \`$DB\`.github_events WHERE $archive AND id IN $dups
                   SETTINGS max_execution_time = 0")"
[ "${after:-1}" = 0 ] || die "$(printf "%'d" "$after") duplicate row(s) are still there after the delete"
log "deleted $(printf "%'d" "$before") duplicate archive row(s)"

# The recent-ids table still holds the deleted copies under their archive hours, which the
# monitor would count as cross-hour duplicates until they age out. Refilled from the table as it
# now is; the view goes on adding new inserts meanwhile, and an id twice in it does no harm.
ch_query "TRUNCATE TABLE \`$GHE_WORK_DB\`.ids"
ghe_ensure_ids
log "done; run lib/publish.sh for readers to see it"
