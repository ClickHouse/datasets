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
# for something earlier. GHE_HISTORY_RELOAD tops up months that are in the table but short.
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

# Strict about parse errors, unlike the hourly path. GHA_SETTINGS tolerates 1,000 bad rows or 1%
# - per file, and a 2011 hourly file has a couple of thousand rows - so a format the structure
# cannot read was skipped silently: the first run loaded 2011-02 with 630,316 of its 676,586
# events. Here a file may lose at most ten rows; a shape change fails the month instead. Every
# 2015-2026 file sampled (one hour a year) parses with no errors at all.
HIST_SETTINGS="$(sed -e 's/input_format_allow_errors_ratio = [0-9.]*/input_format_allow_errors_ratio = 0/' \
                     -e 's/input_format_allow_errors_num = [0-9]*/input_format_allow_errors_num = 10/' <<<"$GHA_SETTINGS")"
[ "$HIST_SETTINGS" != "$GHA_SETTINGS" ] || die "GHA_SETTINGS changed shape; update HIST_SETTINGS"

# The 2011-2014 files are a different shape, and GHA_STRUCT cannot read four of their fields:
#
#   actor            the login as a string, 2012-2014 ("actor":"Carbapen"); the object in 2011
#   payload.issue    the issue id as a number, 2011-2014 - about 5% of all events
#   payload.forkee   the new repository's id as a number, 2011-02 to 2011-05
#   payload.member   the login as a string, 2011-02 to 2011-05
#   pull_request     a number, 2011-06 (287 in a sample of two hours a day)
#
# A number in any object-typed payload key is wrapped as {"id": n}, so the same shape on comment,
# release, review or milestone would not stop the load either. Surveyed 2026-12-19 over two hours
# of every day 2011-2014 for every object-typed key at any depth; the only other scalars are
# payload.head (the push SHA, a string where the structure expects one) and payload.repo (a string
# the structure does not read).
#
# So those months are not read by url() at all. Each hourly file is
# fetched and its lines rewritten into the modern shape - each scalar wrapped in the object it
# stands for, and the file's hour added as `_ft` - and the month is streamed through input() into
# the same gha_select, so the eighty columns stay defined in one place and the native parser
# handles the old "2012/03/11 00:00:12 -0800" dates. The patterns cannot match inside a string
# value: there every quote is escaped, so `"issue":` never appears literally.
GHE_OLD_SED='s/"actor":"([^"\\]*)"/"actor":{"login":"\1"}/; s/"(issue|forkee|pull_request|comment|release|review|milestone)":([0-9]+)/"\1":{"id":\2}/g; s/"member":"([^"\\]*)"/"member":{"login":"\1"}/'

# ghe_fetch_old <name> <hour> <dir> - one hourly file, rewritten to <dir>/<name>.json. Run by
# xargs; a 404 is an hour GH Archive never published, anything else fails the month.
ghe_fetch_old() {
    local name="$1" hour="$2" dir="$3" code
    code="$(curl -s --retry 5 --retry-delay 5 -o "$dir/$name.gz" -w '%{http_code}' "$GHA/$name.json.gz")" || { echo "$name: curl failed" >&2; return 1; }
    case "$code" in
        200) ;;
        404) rm -f "$dir/$name.gz"; return 0 ;;
        *)   echo "$name: HTTP $code" >&2; return 1 ;;
    esac
    gzip -dc "$dir/$name.gz" | sed -E -e "s/^\{/{\"_ft\":\"$hour\",/" -e "$GHE_OLD_SED" > "$dir/$name.json" \
        || { echo "$name: could not decompress" >&2; return 1; }
    rm -f "$dir/$name.gz"
    # A line that is not an object would be read without its hour; there should be none.
    if grep -q -v -E '^(\{|$)' "$dir/$name.json"; then echo "$name: a line that is not a JSON object" >&2; return 1; fi
}
export -f ghe_fetch_old
export GHA GHE_OLD_SED

# ghe_insert_old <YYYY-MM-01> <staging> <range> - load one 2011-2014 month into <staging>.
ghe_insert_old() {
    local month="$1" s="$2" range="$3" dir rc=0
    dir="$WORK_DIR/old-$(sql_scalar "formatDateTime(toDate('$month'), '%Y-%m')")"
    rm -rf "$dir"; mkdir -p "$dir"
    ch_query "SELECT formatDateTime(h, '%Y-%m-%d-') || toString(toHour(h)), toString(h)
              FROM (SELECT toDateTime('$month') + INTERVAL number HOUR AS h
                    FROM numbers(toUInt64(dateDiff('hour', toDateTime('$month'), toDateTime('$month') + INTERVAL 1 MONTH))))
              FORMAT TSV" \
        | tr '\t' '\n' \
        | xargs -d '\n' -n 2 -P 8 bash -c 'ghe_fetch_old "$1" "$2" "'"$dir"'"' _ || rc=1
    if [ "$rc" = 0 ] && compgen -G "$dir/*.json" >/dev/null; then
        cat "$dir"/*.json | ch --query "INSERT INTO \`$DB\`.\`$s\`
                SELECT * FROM ($(gha_select "input('$GHA_STRUCT, _ft String')" "toDateTime(_ft)" gharchive))
                WHERE id = 0 OR id NOT IN (SELECT id FROM \`$DB\`.github_events WHERE $range AND id > 0)
                FORMAT JSONEachRow" \
            --date_time_input_format best_effort --input_format_skip_unknown_fields 1 \
            --input_format_import_nested_json 1 --input_format_null_as_default 1 \
            --input_format_allow_errors_num 10 --input_format_allow_errors_ratio 0 || rc=1
    elif [ "$rc" = 0 ]; then
        warn "no hourly file of $month was published"
    fi
    rm -rf "$dir"
    return "$rc"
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

    # GHE_HISTORY_RELOAD lists months (YYYY-MM, space separated) to load even though they are in the
    # table: the anti-join on id below adds only what is missing, and the ledger is rewritten from
    # the new totals. It is how a month loaded short is topped up without deleting anything -
    # 2011-02 to 2011-04 lost every IssuesEvent and ForkEvent to the old-format bug.
    reload=0
    case " ${GHE_HISTORY_RELOAD:-} " in *" $ym "*) reload=1 ;; esac
    # The ledger first. Its rows are written only after the month's append, so a month with
    # history rows there is done, and the ledger is a few hundred thousand rows. Counting
    # github_events instead is a minute a month on a busy writer: the restart of 2026-12-24 spent
    # its first twenty minutes getting from 2011-02 to 2011-06. The table is still asked when the
    # ledger has nothing, for a month whose append landed before its ledger rows were written.
    if [ "$reload" = 0 ] && [ "$(ch_query "SELECT count() > 0 FROM \`$DB\`.github_events_hours
                                         WHERE $range AND startsWith(insert_query_id, 'history-')")" = 1 ]; then
        month="$(date_add "$month" '1 MONTH')"
        continue
    fi
    if [ "$reload" = 0 ] && [ "$(ch_query "SELECT count() > 0 FROM \`$DB\`.github_events WHERE source = 'gharchive' AND $range")" = 1 ]; then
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
        if [ "${ym%%-*}" -lt 2015 ]; then
            ghe_insert_old "$month" "$s" "$range" && { ok=1; break; }
        elif ch_query "INSERT INTO \`$DB\`.\`$s\`
                SELECT * FROM ($(gha_select "s3('$GHA_MIRROR/$ym-*.json.gz', NOSIGN, JSONEachRow, '$GHA_STRUCT')" "parseDateTimeBestEffort(replaceRegexpOne(_file, '^(\\\\d+-\\\\d+-\\\\d+)-(\\\\d+)\\\\.json\\\\.gz\$', '\\\\1 \\\\2:00:00'))" gharchive))
                WHERE id = 0 OR id NOT IN (SELECT id FROM \`$DB\`.github_events WHERE $range AND id > 0)
                $dedup
                SETTINGS $HIST_SETTINGS, max_insert_threads = 8, max_download_threads = 8"; then
            ok=1; break
        fi
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\` $DROP_LIMITS"
        warn "month $ym failed to load (attempt $attempt of $attempts)"
        sleep $((attempt * 120))
    done
    [ "$ok" = 1 ] || die "month $ym failed $attempts times; fix the cause and run again - it resumes here"

    rows="$(table_rows "$s")"
    if [ "$reload" = 1 ] && [ "${rows:-0}" = 0 ]; then
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\` $DROP_LIMITS"
        log "month $ym: reloaded, nothing was missing"
        month="$(date_add "$month" '1 MONTH')"
        continue
    fi
    [ "${rows:-0}" -gt 0 ] || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\` $DROP_LIMITS"; die "month $ym produced no rows; the source may not cover it"; }
    append_from_staging github_events "$s" || die "month $ym: the append failed; the staging table $s is left as it was"
    ghe_ledger_month "$month" github_events
    log "month $ym: $(printf "%'d" "$rows") $([ "$reload" = 1 ] && echo "missing events added" || echo events)"
    month="$(date_add "$month" '1 MONTH')"
done
log "history loaded from $from to $until_month"
