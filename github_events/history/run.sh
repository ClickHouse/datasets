#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 480h
# Loads GH Archive's history - 2011-02-12 up to the start of the live window - month by month,
# each month appended atomically through a staging table.
#
#     lib/run.sh github_events history --local
#
# Why not populate. populate resumes after max(file_time), and the table's newest hour is always
# now once the collector runs, so it finds nothing to do; and it stops before the month of the
# earliest firehose row, which is a stray event whose created_at is in 2010. So it could only
# ever backfill a table that had never been updated. This loads a fixed window instead, and it
# runs beside the update daemon rather than behind it: update holds the `write` lock for as long
# as it runs, and this has its own (lib/common.sh). They cannot collide, because update's
# archive pass never goes below GHE_HOURLY_FROM (github_events/lib.sh) and this never goes above
# GHE_HISTORY_UNTIL - set them to the same boundary.
#
# Sources. The S3 mirror holds 2015-01 onwards; 2011-02 to 2014 exist only at data.gharchive.org,
# and url() reads a whole month of those with one glob (hours that were never published are
# skipped, http_skip_not_found_url_for_globs). Sizes measured 2026-12-18: 104,501 mirror files,
# 4.49 TiB for 2015 through 2026.
#
# Resuming. A month is done when the table holds gharchive rows for it - the append is one MOVE
# PARTITION, so a month is there entirely or not at all - and such a month is skipped, its ledger
# rows written from the table if a crash came between the append and the ledger. So the run can
# be stopped and started again at any point, and GHE_HISTORY_FROM only needs changing to reach
# for something earlier.
#
# Deduplication. GH Archive repeats events inside a file (igrigorik/gharchive.org#296): measured
# 23 to 646 a day from 2018 onwards, all within one hourly file. LIMIT 1 BY file_time, id removes
# them - from 2015 only, because every 2012-2014 event has id = 0 and the same LIMIT would
# collapse an hour to one row. Rows already in the table for the month are excluded by id: the
# collector has filed ~100,000 events whose created_at is years old into those months.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse
create_tables
ghe_sync_deletions

from="$(sql_scalar "toStartOfMonth(toDate('${GHE_HISTORY_FROM:-2011-02-01}'))")"
until_month="$(sql_scalar "toStartOfMonth(toDate('${GHE_HISTORY_UNTIL:-2026-08-31}'))")"
attempts="${GHE_HISTORY_ATTEMPTS:-5}"

# The 2011-2014 files cannot be read with GHA_STRUCT as it stands. From 2012 to 2014 `actor` is
# the login as a plain string ("actor":"Carbapen") and the object is in actor_attributes, so a
# Tuple-typed `actor` fails every row; in 2011 it is the usual object. Read it as a string and
# rebuild the tuple, taking login and id out of it when it is an object - the same shape
# gha_select expects, so the eighty columns stay defined in one place. Checked 2026-12-18 on
# hours from 2011-02, 2011-06, 2011-12, 2012-03, 2013-06 and 2014-12: no row fails, no login is
# left as JSON, and 2011 keeps its actor and event ids.
GHA_STRUCT_OLD="${GHA_STRUCT/actor Tuple(login Nullable(String), id Nullable(String))/actor Nullable(String)}"
[ "$GHA_STRUCT_OLD" != "$GHA_STRUCT" ] || die "GHA_STRUCT no longer declares actor as expected; update GHA_STRUCT_OLD"

# ghe_month_source <YYYY-MM> -> a table function (or subquery) reading every hourly file of that month.
ghe_month_source() {
    local ym="$1"
    if [ "${ym%%-*}" -ge 2015 ]; then
        echo "s3('$GHA_MIRROR/$ym-*.json.gz', NOSIGN, JSONEachRow, '$GHA_STRUCT')"
    else
        echo "(SELECT * REPLACE (CAST(if(startsWith(actor, '{'),
                    tuple(JSONExtractString(actor, 'login'), nullIf(trimBoth(JSONExtractRaw(actor, 'id'), '\"'), '')),
                    tuple(actor, NULL)), 'Tuple(login Nullable(String), id Nullable(String))') AS actor),
                  _file AS _file
              FROM url('$GHA/$ym-{01..31}-{0..23}.json.gz', JSONEachRow, '$GHA_STRUCT_OLD'))"
    fi
}

# ghe_ledger_month <YYYY-MM-01> <from table> - one ledger row an hour, from what is in <from table>.
ghe_ledger_month() {
    ch_query "INSERT INTO \`$DB\`.github_events_hours
        (file_time, gharchive_events, gharchive_new_events, gharchive_bytes, insert_query_id, source, loaded_at)
        SELECT file_time, count(), count(), 0, 'history-$(sql_scalar "formatDateTime(toDate('$1'), '%Y-%m')")', 'gharchive', now()
        FROM \`$DB\`.\`$2\`
        WHERE source = 'gharchive' AND file_time >= toDateTime('$1') AND file_time < toDateTime('$1') + INTERVAL 1 MONTH
        GROUP BY file_time"
}

month="$from"
while [ "$month" \< "$until_month" ] || [ "$month" = "$until_month" ]; do
    ym="$(sql_scalar "formatDateTime(toDate('$month'), '%Y-%m')")"
    range="file_time >= toDateTime('$month') AND file_time < toDateTime('$month') + INTERVAL 1 MONTH"

    if [ "$(ch_query "SELECT count() > 0 FROM \`$DB\`.github_events WHERE source = 'gharchive' AND $range")" = 1 ]; then
        if [ "$(ch_query "SELECT count() = 0 FROM \`$DB\`.github_events_hours WHERE $range")" = 1 ]; then
            log "month $ym is in the table without ledger rows; writing them from the table"
            ghe_ledger_month "$month" github_events
        fi
        month="$(date_add "$month" '1 MONTH')"
        continue
    fi

    dedup=""
    [ "${ym%%-*}" -ge 2015 ] && dedup="LIMIT 1 BY file_time, id"
    ok=0
    for attempt in $(seq 1 "$attempts"); do
        log "loading month $ym (attempt $attempt)"
        s="$(create_staging github_events github_events_history_staging)"
        if ch_query "INSERT INTO \`$DB\`.\`$s\`
                SELECT * FROM ($(gha_select "$(ghe_month_source "$ym")" "parseDateTimeBestEffort(replaceRegexpOne(_file, '^(\\\\d+-\\\\d+-\\\\d+)-(\\\\d+)\\\\.json\\\\.gz\$', '\\\\1 \\\\2:00:00'))" gharchive))
                WHERE id = 0 OR id NOT IN (SELECT id FROM \`$DB\`.github_events WHERE $range AND id > 0)
                $dedup
                SETTINGS $GHA_SETTINGS, max_insert_threads = 8, max_download_threads = 8,
                         http_skip_not_found_url_for_globs = 1"; then
            ok=1; break
        fi
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\` $DROP_LIMITS"
        warn "month $ym failed to load (attempt $attempt of $attempts)"
        sleep $((attempt * 120))
    done
    [ "$ok" = 1 ] || die "month $ym failed $attempts times; fix the cause and run again - it resumes here"

    rows="$(table_rows "$s")"
    [ "${rows:-0}" -gt 0 ] || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\` $DROP_LIMITS"; die "month $ym produced no rows; the source may not cover it"; }
    append_from_staging github_events "$s" || die "month $ym: the append failed; the staging table $s is left as it was"
    ghe_ledger_month "$month" github_events
    log "month $ym: $(printf "%'d" "$rows") events"
    month="$(date_add "$month" '1 MONTH')"
done
log "history loaded from $from to $until_month"
