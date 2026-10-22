#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 20 * * * *
# timeout: 12h
# Loads every hourly file after max(file_time) from BOTH archives, merged and deduplicated on the
# event id: GH Archive always, OpenDigger as well from 2026-09-06 when it can be fetched inside
# its time budget. An hour OpenDigger could not serve is loaded from GH Archive alone and left
# marked for backfill-opendigger to top up.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse aws wget curl
create_tables
cd "$WORK_DIR"

# GHE_FROM starts at a given hour instead of after the last one loaded. The ordinary path is to
# resume from max(file_time), which the projection answers instantly; the override exists for
# loading a window on its own - a fresh table, or a stretch that needs redoing.
if [ -n "${GHE_FROM:-}" ]; then
    t="$(sql_scalar "toDateTime('$GHE_FROM')")"
else
    last="$(ch_query "SELECT max(file_time) FROM \`$DB\`.github_events")"
    [ "$last" != "1970-01-01 00:00:00" ] || die "table is empty; run populate first, or set GHE_FROM"
    t="$(sql_scalar "toDateTime('$last') + INTERVAL 1 HOUR")"
fi
# GHE_UNTIL stops early; without it the loop runs up to an hour ago.
until_t="${GHE_UNTIL:-}"

while [ "$(sql_scalar "toDateTime('$t') < now() - INTERVAL 1 HOUR")" = 1 ]; do
    [ -z "$until_t" ] || [ "$(sql_scalar "toDateTime('$t') <= toDateTime('$until_t')")" = 1 ] || break
    f="$(ghe_file "$t")"
    rc=0; ghe_load_hour "$t" || rc=$?
    if [ "$rc" = 0 ]; then
        :
    elif [ "$rc" = 1 ]; then
        # GH Archive has not published it. Wait, unless it is old enough that it never will -
        # then record an empty hour so the table does not stall on a hole that is permanent.
        if [ "$(sql_scalar "toDateTime('$t') < now() - INTERVAL 3 DAY")" = 1 ]; then
            warn "$f is missing from both archives after 3 days; recording an empty hour"
            ch_query "INSERT INTO \`$DB\`.github_events (id, source, file_time, event_type, created_at)
                      VALUES (0, 'none', toDateTime('$t'), 'Event', toDateTime('$t'))"
            ghe_ledger "$t" "" 0 0 0 1 0 0 ''
        else
            log "$f not published yet"; break
        fi
    else
        die "$f failed to load"
    fi
    t="$(sql_scalar "toDateTime('$t') + INTERVAL 1 HOUR")"
done
