#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 15 * * * *
# timeout: 6h
# Loads every hour after max(time) that Wikimedia has published (files appear with a delay of 1-2 hours).
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse aws wget curl
create_tables
cd "$WORK_DIR"
last="$(ch_query "SELECT max(time) FROM \`$DB\`.wikistat")"
[ "$last" != "1970-01-01 00:00:00" ] || die "table is empty; run populate first"
t="$(sql_scalar "toDateTime('$last') + INTERVAL 1 HOUR")"
while [ "$(sql_scalar "toDateTime('$t') < now() - INTERVAL 1 HOUR")" = 1 ]; do
    log "loading $t"
    rc=0; wikistat_load_hour "$t" || rc=$?
    if [ $rc = 2 ]; then
        if [ "$(sql_scalar "toDateTime('$t') < now() - INTERVAL 3 DAY")" = 1 ]; then
            warn "$t is missing at Wikimedia for more than 3 days; inserting an empty marker row to move on"
            ch_query "INSERT INTO \`$DB\`.wikistat VALUES (toDateTime('$t'), '', '', '', 0)"
        else
            log "$t not published yet"; break
        fi
    elif [ $rc != 0 ]; then die "failed to load $t"; fi
    t="$(sql_scalar "toDateTime('$t') + INTERVAL 1 HOUR")"
done
