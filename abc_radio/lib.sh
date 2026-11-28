# The ABC's music play logs: https://music.abcradio.net.au/api/v1/plays/search.json
#
# The JSON API behind the "recently played" lists of triple j, Double J, ABC Jazz, ABC Country,
# ABC Classic and the rest. Anonymous, no key, no stated rate limit and no stated licence. It takes
#
#   station=<service_id>   optional; without it, every station at once
#   from=, to=             ISO 8601; both ends inclusive, to the second (measured: a play at
#                          00:00:21 is returned by to=00:00:21 and not by to=00:00:20)
#   order=asc|desc, limit (100 at most - more is quietly treated as 100), offset
#
# and answers {"total", "offset", "limit", "items": [...]}. `total` is capped at 10,000, so the unit
# of work has to be a window that holds fewer plays than that, and one UTC day across all stations
# is: 1,600 to 3,100 plays a day over the whole history (one day sampled per month, 2014-05 to
# 2026-11; the largest was 3,055). Under the cap `total` is exact - on 2019-07-01 it said 2,557 and
# the pages delivered 2,557 distinct plays, none outside the day.
#
# The first play in the API is at 2014-04-27 06:49:01 UTC, on ABC Classic. Nothing is earlier:
# order=asc with no window starts there.
#
# Pages are verbose - about 1.1 MB per 100 plays, most of it artwork in eight sizes and search links
# to Spotify, Apple and YouTube, none of which is kept - and take about a second each, uncompressed
# (the server ignores Accept-Encoding). About 25 pages a day, 4,600 days: some 115,000 requests and
# 120 GB over the wire for the whole history - measured at 0.9 to 1.1 s of wall time per page with
# two days in flight, so 30 to 35 hours. Nothing is mirrored to raw/: the pages are 99%
# presentation, and the source keeps them.

ABC_RADIO_API="${ABC_RADIO_API:-https://music.abcradio.net.au/api/v1}"
ABC_RADIO_FIRST_DAY="${ABC_RADIO_FIRST_DAY:-2014-04-27}"
# Two days in flight, so two requests at a time: a public API run by a broadcaster, with no published
# limits, is owed that much restraint.
ABC_RADIO_JOBS="${ABC_RADIO_JOBS:-2}"
ABC_RADIO_UA='ClickHouse-datasets/1.0 (+https://github.com/ClickHouse/datasets)'
# --retry covers the answers that mean "not now" - 429, 5xx, timeouts - and honours Retry-After.
# Not --retry-all-errors: a 403 is a refusal, and asking five more times is the wrong reply to it.
# The speed floor is for the stall: in the smoke test two pages of 67 stopped part-way, at 590 KB
# and 680 KB of a megabyte, and sat there until a two-minute cap ended them. A page normally
# arrives in about a second, so twenty seconds under 10 KB/s is a stall, and a retry gets it.
ABC_RADIO_CURL=(curl -sS --fail --retry 5 --retry-delay 10 --retry-max-time 600 --max-time 90 --speed-limit 10000 --speed-time 20
                -A "$ABC_RADIO_UA")
# Consecutive failed days before the run stops. A day's pages are already retried by curl, so a
# day that still fails is either a refusal or a fault in this loader; either way, three in a row
# means the remaining days would fail the same way, and walking them would turn a pause into a
# silently partial dataset.
ABC_RADIO_MAX_FAILED_DAYS="${ABC_RADIO_MAX_FAILED_DAYS:-3}"

# Not $WORK_DIR, which is per action: the daily update hands its days to populate/run.sh --unit,
# and a marker a worker raised in populate's directory would never be seen by an update looking in
# its own. populate and update share the dataset's write lock, so one directory is safe.
ABC_RADIO_WORK="$STATE_DIR/run"
mkdir -p "$ABC_RADIO_WORK"

abc_radio_blocked() { [ -e "$ABC_RADIO_WORK/blocked" ]; }

# abc_radio_day_failed <day> <reason> - count a failure; raise the marker on the threshold.
abc_radio_day_failed() {
    warn "$1: $2"
    echo "$1" >> "$ABC_RADIO_WORK/failed_streak"
    if [ "$(wc -l < "$ABC_RADIO_WORK/failed_streak")" -ge "$ABC_RADIO_MAX_FAILED_DAYS" ]; then
        printf '%s: %s\n' "$1" "$2" > "$ABC_RADIO_WORK/blocked"
    fi
    return 1
}

# abc_radio_page <day> <offset> <out> - one page of a day's plays, validated as the JSON we expect.
abc_radio_page() {
    local day="$1" offset="$2" out="$3"
    "${ABC_RADIO_CURL[@]}" -o "$out" \
        "$ABC_RADIO_API/plays/search.json?limit=100&order=asc&offset=$offset&from=${day}T00:00:00Z&to=${day}T23:59:59Z" \
        || return 1
    # A 200 that is not this shape - a maintenance page, a captcha - is a failure, not an empty day.
    jq -e '(.total | type == "number") and (.items | type == "array")' "$out" >/dev/null 2>&1
}

# abc_radio_load_day <YYYY-MM-DD>
#
# Fetch every page of the day, check the pages against the API's own count, insert, then write the
# ledger row. Interrupted anywhere, the day is simply loaded again: the table is a
# ReplacingMergeTree on the play, so a second copy of the day collapses into the first, and the
# ledger row is written last, so a day is never recorded that was not inserted.
abc_radio_load_day() {
    local day="$1"
    abc_radio_blocked && return 0
    local dir="$ABC_RADIO_WORK/pages/$day"
    rm -rf "$dir"; mkdir -p "$dir"

    abc_radio_page "$day" 0 "$dir/0.json" || { abc_radio_day_failed "$day" "first page failed"; return 1; }
    local total offset pages=1
    total="$(jq -r .total "$dir/0.json")"
    # A day at the cap would be silently truncated to 10,000 plays. The busiest day sampled is a
    # third of that, so this is not expected - and if it ever happens, the window has to shrink.
    if [ "$total" -ge 10000 ]; then
        printf '%s: %s plays, at the API cap\n' "$day" "$total" > "$ABC_RADIO_WORK/blocked"
        die "$day: the API reports $total plays, which is its cap; a day is no longer a small enough window"
    fi
    for (( offset = 100; offset < total; offset += 100 )); do
        abc_radio_page "$day" "$offset" "$dir/$offset.json" \
            || { abc_radio_day_failed "$day" "page at offset $offset failed"; return 1; }
        pages=$((pages + 1))
    done

    # Distinct plays delivered, and any that fall outside the day asked for.
    local fetched outside
    fetched="$(jq -r '.items[].arid' "$dir"/*.json | sort -u | wc -l)"
    outside="$(jq -r --arg a "${day}T00:00:00" --arg b "${day}T23:59:59" \
        '.items[] | select(.played_time[0:19] < $a or .played_time[0:19] > $b) | .arid' "$dir"/*.json | wc -l)"
    [ "$outside" = 0 ] || { abc_radio_day_failed "$day" "$outside play(s) outside the day"; return 1; }
    # On a finished day the pages must deliver exactly what `total` promised. On today and
    # yesterday the log is still being written, so the count can move between the first page and
    # the last; those days are reloaded on every run until they settle, and are not held to it.
    if [ "$fetched" != "$total" ] && [[ "$day" < "$(date -u -d yesterday +%F)" ]]; then
        abc_radio_day_failed "$day" "the API said $total plays and the pages held $fetched"
        return 1
    fi

    local rows=0
    if [ "$fetched" -gt 0 ]; then
        local qid="abc_radio-$day-$(date -u +%s%N)"
        INSERT_QUERY_ID="$qid" ch_insert_local abc_radio_plays \
            "$(sed "s#{pages}#$dir/*.json#" "$DATASET_DIR/extract/plays.sql")" \
            || { abc_radio_day_failed "$day" "insert failed"; return 1; }
        rows="$(inserted_rows "$qid")"
        # The extract unrolls every item, so it writes exactly as many rows as the pages held
        # (duplicates within a day included - there are none, and the table would collapse them).
        local items
        items="$(jq -r '.items | length' "$dir"/*.json | awk '{s += $1} END {print s + 0}')"
        [ "$rows" = "$items" ] \
            || { abc_radio_day_failed "$day" "the pages held $items plays and the insert wrote $rows"; return 1; }
    fi

    ch_query "INSERT INTO \`$DB\`.abc_radio_days (day, api_total, rows_fetched, rows_loaded, pages)
              VALUES ('$day', $total, $fetched, $rows, $pages)" >/dev/null
    : > "$ABC_RADIO_WORK/failed_streak"
    rm -rf "$dir"
    log "$day: $total plays, $pages page(s)"
}

# abc_radio_load_stations - the station list, ten rows, appended every run.
abc_radio_load_stations() {
    local f="$ABC_RADIO_WORK/services.json" n
    "${ABC_RADIO_CURL[@]}" -o "$f" "$ABC_RADIO_API/services.json?limit=100" \
        || die "the station list could not be fetched"
    n="$(jq -r '.items | length' "$f")"
    [ "$n" -ge 9 ] || die "the station list has $n entries; expected ten"
    ch_insert_local abc_radio_stations "
        SELECT JSONExtractString(s, 'service_id') AS service_id,
               JSONExtractString(s, 'arid') AS station_id,
               JSONExtractString(s, 'name') AS name,
               JSONExtractString(s, 'description') AS description
        FROM file('$f', JSONAsString) ARRAY JOIN JSONExtractArrayRaw(json, 'items') AS s"
    log "$n stations"
}

# abc_radio_pending_days <out> - the days to fetch, newest first, written to <out>.
#
# Every day from the first to today, less the days the ledger holds a *settled* load of: one taken
# at least a whole day after the day ended. So today and the two days before it are fetched on
# every run, and each day is fetched one last time once it can no longer be in progress - the log
# of a day is still being written until midnight, and an entry or a correction can land in the
# hours after. That rule is the whole of the update: the daily run is this same loader, and it
# finds those three days pending.
#
# Written to a file rather than read through a process substitution, so that a failed ledger
# query stops the run here. Inside <( ) it would have produced an empty "already loaded" list, and
# the run would have quietly refetched all twelve years.
#
#   ABC_RADIO_FROM / ABC_RADIO_TO   narrow the range (smoke tests only)
#   ABC_RADIO_ONLY=2019-07-01,...   just these days (smoke tests only)
abc_radio_pending_days() {
    local out="$1" from="${ABC_RADIO_FROM:-$ABC_RADIO_FIRST_DAY}" to="${ABC_RADIO_TO:-$(date -u +%F)}"
    local settled="$ABC_RADIO_WORK/settled.txt" all="$ABC_RADIO_WORK/all_days.txt"
    ch_query "SELECT day FROM \`$DB\`.abc_radio_days FINAL
              WHERE loaded_at >= toDateTime(day + 2, 'UTC')" > "$settled"
    if [ -n "${ABC_RADIO_ONLY:-}" ]; then
        tr ',' '\n' <<<"$ABC_RADIO_ONLY" > "$all"
    else
        ch_local --query "SELECT toDate('$from') + number
                          FROM numbers(dateDiff('day', toDate('$from'), toDate('$to')) + 1)" > "$all"
    fi
    # grep -v exits 1 when it selects nothing, which is a legitimate answer here; an empty pattern
    # file (the first run) makes -F match nothing, so every day is pending, as it should be.
    { grep -vxFf "$settled" "$all" || true; } | sort -r > "$out"
}

# abc_radio_run - the stations, then every pending day, ABC_RADIO_JOBS at a time.
abc_radio_run() {
    ensure_prereqs clickhouse curl jq
    create_tables
    abc_radio_load_stations
    rm -f "$ABC_RADIO_WORK/blocked"; : > "$ABC_RADIO_WORK/failed_streak"

    local todo
    abc_radio_pending_days "$ABC_RADIO_WORK/todo.txt"
    mapfile -t todo < "$ABC_RADIO_WORK/todo.txt"
    # Never empty: today is always pending. An empty list means the day arithmetic broke, and
    # "nothing to do" would hide that for good.
    [ ${#todo[@]} -gt 0 ] || die "no pending days; today at least should always be one"
    log "${#todo[@]} day(s) to load, $ABC_RADIO_JOBS at a time"

    local rc=0
    export DATASETS_NO_LOCK=1
    printf '%s\n' "${todo[@]}" | xargs -P "$ABC_RADIO_JOBS" -L1 "$DATASET_DIR/populate/run.sh" --unit || rc=$?
    if abc_radio_blocked; then
        die "stopped: $(cat "$ABC_RADIO_WORK/blocked"); the remaining days are still pending and the next run resumes them"
    fi
    [ "$rc" = 0 ] || die "some days failed (xargs exit $rc); they are still pending"
    log "done: $(ch_query "SELECT count() FROM \`$DB\`.abc_radio_plays FINAL") plays"
}
