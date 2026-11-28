# Radio Browser, the community directory of internet radio stations: https://www.radio-browser.info
#
# Two sources, five tables.
#
# The API (https://api.radio-browser.info, one server at the time of writing, de1) serves the
# present state of the directory and three short logs:
#
#   /json/stations?hidebroken=false   every station, 62 MB of JSON in six pages
#                                     -> radio_browser_stations, one snapshot per UTC day
#   /json/stations/changed            every version of every station since 2026-01-14, paged
#                                     -> radio_browser_changes, incrementally
#   /json/clicks                      the last 24 hours of listens, paged
#                                     -> radio_browser_clicks, every six hours
#   /json/checks                      the last 14 days of stream checks, paged
#                                     -> radio_browser_checks, once a day
#
# and https://backups.radio-browser.info/ keeps the last 90 daily dumps of the station list in a
# thin eleven-column form -> radio_browser_backups, each file once.
#
# Paging. A request with a large `limit` gets a 502 from the proxy in front of the API (tried
# 2026-11-28 with limit=100000 on /json/stations/changed), so the three logs are read 10,000 rows at
# a time with the documented `last<kind>uuid` cursor. A cursor the server does not know - a click
# that has aged out, say - is not an error: the server starts again from the oldest row it has
# (verified for clicks and changes with an all-zero uuid). That makes a resumed run overlap, never
# skip, and the overlap is why those three tables are ReplacingMergeTree on their uuid.
#
# Politeness. One request at a time, a second between pages, the User-Agent the API asks for, and a
# run that stops on a source that keeps refusing rather than carrying on through its queue: every
# failure here is a `die`, so a blocked run ends at the first unit and the next run starts again.

RB_UA="${RB_UA:-ClickHouse-datasets/1.0 (+https://github.com/ClickHouse/datasets)}"
RB_BACKUPS_URL="${RB_BACKUPS_URL:-https://backups.radio-browser.info/}"
RB_PAGE=10000
# Smoke-test narrowing only; unset, every endpoint is read to its end and every backup is loaded.
#   RB_MAX_PAGES=N      stop each paged endpoint after N pages (the cursor resumes next run)
#   RB_BACKUPS_LIMIT=N  load only the oldest N pending backup files
#   RB_FORCE_DAILY=1    run the once-a-day units even if today's is already in the ledger
RB_MAX_PAGES="${RB_MAX_PAGES:-1000}"
RB_BACKUPS_LIMIT="${RB_BACKUPS_LIMIT:-0}"

# rb_server - the API host to use. The documented way to find one is the round-robin name's server
# list; RB_SERVER overrides it.
rb_server() {
    if [ -z "${RB_SERVER:-}" ]; then
        RB_SERVER="$(curl -fsS --max-time 60 -A "$RB_UA" https://all.api.radio-browser.info/json/servers \
                     | python3 -I -c 'import json,sys,random; s=sorted({x["name"] for x in json.load(sys.stdin)}); random.shuffle(s); print(s[0] if s else "")')" \
            || die "could not list the API servers"
        [ -n "$RB_SERVER" ] || die "the API server list is empty"
        log "using API server $RB_SERVER"
    fi
    echo "$RB_SERVER"
}

# rb_get <url> <out> - one GET into a file, retried on 429/5xx/timeouts with a growing pause, and a
# `die` when it will not succeed: see "Politeness" above.
rb_get() {
    local url="$1" out="$2" code attempt=0
    while :; do
        code="$(curl -sS --max-time "${RB_MAX_TIME:-900}" -A "$RB_UA" -o "$out.part" -w '%{http_code}' "$url" 2>/dev/null)" || code="${code:-000}"
        if [ "$code" = 200 ]; then mv -f "$out.part" "$out"; return 0; fi
        rm -f "$out.part"
        case "$code" in
            429|5??|000) ;;
            *) die "HTTP $code from $url" ;;
        esac
        attempt=$((attempt + 1))
        [ "$attempt" -lt 5 ] || die "HTTP $code from $url, five times; stopping rather than going on without it"
        warn "HTTP $code from $url; retrying in $((attempt * 30)) s"
        sleep $((attempt * 30))
    done
}

# rb_page_info <file> <uuid field> - "<rows> <uuid of the last row>" for one page of JSON.
rb_page_info() {
    python3 -I -c '
import json, sys
a = json.load(open(sys.argv[1]))
if not isinstance(a, list): sys.exit("not a JSON array")
print(len(a), a[-1][sys.argv[2]] if a else "-")' "$1" "$2"
}

# rb_page <endpoint> <cursor param> <uuid field> <start uuid or ''> <dir>
# Reads an endpoint page by page into <dir>/NNNNN.json. Leaves the cursor for the next run in
# <dir>/last_uuid (the start uuid if nothing new came) and the row count in <dir>/rows.
rb_page() {
    local ep="$1" param="$2" field="$3" cursor="$4" dir="$5" server i=0 n last total=0 url f prev=""
    server="$(rb_server)"
    rm -rf "$dir"; mkdir -p "$dir"
    while :; do
        i=$((i + 1))
        f="$dir/$(printf %05d "$i").json"
        url="https://$server/json/$ep?limit=$RB_PAGE"
        [ -z "$cursor" ] || url="$url&$param=$cursor"
        rb_get "$url" "$f"
        read -r n last < <(rb_page_info "$f" "$field") || die "$ep page $i is not a JSON array"
        total=$((total + n))
        if [ "$n" = 0 ]; then rm -f "$f"; break; fi
        # A cursor the server ignored would page the same rows for ever.
        [ "$last" != "$prev" ] || die "$ep: page $i ended on the same uuid as page $((i - 1)); the cursor is not advancing"
        prev="$last"; cursor="$last"
        [ "$n" -ge "$RB_PAGE" ] || break
        if [ "$i" -ge "$RB_MAX_PAGES" ]; then
            warn "$ep: stopping after $i pages (RB_MAX_PAGES); the next run continues from here"
            break
        fi
        sleep 1
    done
    echo "$cursor" > "$dir/last_uuid"
    echo "$total" > "$dir/rows"
    log "$ep: $total rows in $i request(s)"
}

# rb_list <expr> - a comma-separated field as an array, trimmed, with empty elements dropped.
rb_list() { printf "arrayFilter(t -> t != '', arrayMap(t -> trimBoth(t), splitByChar(',', ifNull(%s, ''))))" "$1"; }
# rb_time <expr> - "YYYY-MM-DD HH:MM:SS" in UTC (the API's non-ISO copy of every time) or NULL.
rb_time() { printf "toDateTimeOrNull(nullIf(%s, ''), 'UTC')" "$1"; }
# rb_uuid <expr> - a uuid that must be there: NULL becomes '' and toUUID('') throws, so a missing
# key field fails the insert instead of loading as the zero uuid.
rb_uuid() { printf "toUUID(assumeNotNull(%s))" "$1"; }

# Every column is read as a string, whatever the JSON holds, and converted below: schema inference
# reads a sample and commits, and a field that is an integer in the sample and something else
# later fails a hundred thousand rows in. A field missing from the JSON reads as NULL rather than
# failing, which is why the monitor checks the shape of the data and not just its row count.
RB_STATION_FIELDS='changeuuid Nullable(String), stationuuid Nullable(String), serveruuid Nullable(String), name Nullable(String), url Nullable(String), url_resolved Nullable(String), homepage Nullable(String), favicon Nullable(String), tags Nullable(String), country Nullable(String), countrycode Nullable(String), iso_3166_2 Nullable(String), state Nullable(String), language Nullable(String), languagecodes Nullable(String), votes Nullable(String), lastchangetime Nullable(String), codec Nullable(String), bitrate Nullable(String), hls Nullable(String), lastcheckok Nullable(String), lastchecktime Nullable(String), lastcheckoktime Nullable(String), lastlocalchecktime Nullable(String), clicktimestamp Nullable(String), clickcount Nullable(String), clicktrend Nullable(String), ssl_error Nullable(String), geo_lat Nullable(String), geo_long Nullable(String), has_extended_info Nullable(String)'

# rb_stations_select <file> <snapshot time "YYYY-MM-DD HH:MM:SS">
rb_stations_select() {
    local f="$1" t="$2"
    cat <<SQL
SELECT
    toDate(toDateTime('$t', 'UTC')) AS snapshot_date,
    toDateTime('$t', 'UTC') AS snapshot_time,
    $(rb_uuid stationuuid) AS stationuuid,
    $(rb_uuid changeuuid) AS changeuuid,
    toUUIDOrNull(serveruuid) AS serveruuid,
    ifNull(name, '') AS name,
    ifNull(url, '') AS url,
    ifNull(url_resolved, '') AS url_resolved,
    ifNull(homepage, '') AS homepage,
    ifNull(favicon, '') AS favicon,
    $(rb_list tags) AS tags,
    ifNull(country, '') AS country,
    ifNull(countrycode, '') AS countrycode,
    ifNull(iso_3166_2, '') AS iso_3166_2,
    ifNull(state, '') AS state,
    $(rb_list language) AS language,
    $(rb_list languagecodes) AS languagecodes,
    toUInt32OrZero(ifNull(votes, '')) AS votes,
    assumeNotNull($(rb_time lastchangetime)) AS lastchangetime,
    ifNull(codec, '') AS codec,
    toUInt32OrZero(ifNull(bitrate, '')) AS bitrate,
    toUInt8OrZero(ifNull(hls, '')) AS hls,
    toUInt8OrZero(ifNull(lastcheckok, '')) AS lastcheckok,
    $(rb_time lastchecktime) AS lastchecktime,
    $(rb_time lastcheckoktime) AS lastcheckoktime,
    $(rb_time lastlocalchecktime) AS lastlocalchecktime,
    $(rb_time clicktimestamp) AS clicktimestamp,
    toUInt32OrZero(ifNull(clickcount, '')) AS clickcount,
    toInt32OrZero(ifNull(clicktrend, '')) AS clicktrend,
    toUInt8OrZero(ifNull(ssl_error, '')) AS ssl_error,
    toFloat64OrNull(geo_lat) AS geo_lat,
    toFloat64OrNull(geo_long) AS geo_long,
    toUInt8(ifNull(has_extended_info, '') = 'true') AS has_extended_info
FROM file('$f', JSONEachRow, '$RB_STATION_FIELDS')
-- The list is read in pages by offset (see rb_load_stations), and a station added between two
-- requests shifts the pages after it by one, so the row at a page boundary can arrive twice.
LIMIT 1 BY stationuuid
SQL
}

# rb_backup_select <file> <backup time "YYYY-MM-DD HH:MM:SS">
rb_backup_select() {
    local f="$1" t="$2"
    cat <<SQL
SELECT
    toDateTime('$t', 'UTC') AS backup_time,
    $(rb_uuid stationuuid) AS stationuuid,
    ifNull(name, '') AS name,
    ifNull(url_stream, '') AS url,
    ifNull(url_homepage, '') AS homepage,
    ifNull(url_favicon, '') AS favicon,
    $(rb_list tags) AS tags,
    ifNull(iso_3166_1, '') AS countrycode,
    ifNull(iso_3166_2, '') AS iso_3166_2,
    $(rb_list iso_639) AS languagecodes,
    toFloat64OrNull(geo_lat) AS geo_lat,
    toFloat64OrNull(geo_long) AS geo_long
FROM file('$f', JSONEachRow, 'stationuuid Nullable(String), name Nullable(String), url_stream Nullable(String), url_homepage Nullable(String), url_favicon Nullable(String), tags Nullable(String), iso_3166_1 Nullable(String), iso_3166_2 Nullable(String), iso_639 Nullable(String), geo_lat Nullable(String), geo_long Nullable(String)')
SQL
}

rb_changes_select() {
    cat <<SQL
SELECT
    $(rb_uuid stationuuid) AS stationuuid,
    assumeNotNull($(rb_time lastchangetime)) AS lastchangetime,
    $(rb_uuid changeuuid) AS changeuuid,
    ifNull(name, '') AS name,
    ifNull(url, '') AS url,
    ifNull(homepage, '') AS homepage,
    ifNull(favicon, '') AS favicon,
    $(rb_list tags) AS tags,
    ifNull(country, '') AS country,
    ifNull(countrycode, '') AS countrycode,
    ifNull(iso_3166_2, '') AS iso_3166_2,
    ifNull(state, '') AS state,
    $(rb_list language) AS language,
    $(rb_list languagecodes) AS languagecodes,
    toUInt32OrZero(ifNull(votes, '')) AS votes,
    toFloat64OrNull(geo_lat) AS geo_lat,
    toFloat64OrNull(geo_long) AS geo_long
FROM file('$1/*.json', JSONEachRow, 'changeuuid Nullable(String), stationuuid Nullable(String), name Nullable(String), url Nullable(String), homepage Nullable(String), favicon Nullable(String), tags Nullable(String), country Nullable(String), countrycode Nullable(String), iso_3166_2 Nullable(String), state Nullable(String), language Nullable(String), languagecodes Nullable(String), votes Nullable(String), lastchangetime Nullable(String), geo_lat Nullable(String), geo_long Nullable(String)')
SQL
}

rb_clicks_select() {
    cat <<SQL
SELECT
    $(rb_uuid stationuuid) AS stationuuid,
    assumeNotNull($(rb_time clicktimestamp)) AS click_time,
    $(rb_uuid clickuuid) AS clickuuid
FROM file('$1/*.json', JSONEachRow, 'stationuuid Nullable(String), clickuuid Nullable(String), clicktimestamp Nullable(String)')
SQL
}

rb_checks_select() {
    cat <<SQL
SELECT
    $(rb_uuid stationuuid) AS stationuuid,
    assumeNotNull($(rb_time timestamp)) AS check_time,
    $(rb_uuid checkuuid) AS checkuuid,
    ifNull(source, '') AS source,
    toUInt8OrZero(ifNull(ok, '')) AS ok,
    ifNull(codec, '') AS codec,
    toUInt32OrZero(ifNull(bitrate, '')) AS bitrate,
    toUInt8OrZero(ifNull(hls, '')) AS hls,
    toUInt32OrNull(sampling) AS sampling,
    toUInt32OrZero(ifNull(timing_ms, '')) AS timing_ms,
    toUInt8OrZero(ifNull(ssl_error, '')) AS ssl_error,
    ifNull(urlcache, '') AS urlcache,
    server_software,
    toUInt8OrZero(ifNull(metainfo_overrides_database, '')) AS metainfo_overrides_database,
    toUInt8OrNull(public) AS public,
    name, description, tags, countrycode, countrysubdivisioncode, languagecodes,
    homepage, favicon, loadbalancer, do_not_index,
    toFloat64OrNull(geo_lat) AS geo_lat,
    toFloat64OrNull(geo_long) AS geo_long
FROM file('$1/*.json', JSONEachRow, 'stationuuid Nullable(String), checkuuid Nullable(String), source Nullable(String), codec Nullable(String), bitrate Nullable(String), hls Nullable(String), ok Nullable(String), timestamp Nullable(String), urlcache Nullable(String), metainfo_overrides_database Nullable(String), public Nullable(String), name Nullable(String), description Nullable(String), tags Nullable(String), countrycode Nullable(String), homepage Nullable(String), favicon Nullable(String), loadbalancer Nullable(String), do_not_index Nullable(String), countrysubdivisioncode Nullable(String), server_software Nullable(String), sampling Nullable(String), timing_ms Nullable(String), languagecodes Nullable(String), ssl_error Nullable(String), geo_lat Nullable(String), geo_long Nullable(String)')
SQL
}

# rb_ledger <kind> <unit> <rows> <min_time|NULL> <max_time|NULL> <last_uuid> <source_count|NULL> <bytes>
rb_ledger() {
    local q_min="NULL" q_max="NULL"
    [ "$4" = NULL ] || q_min="toDateTime('$4', 'UTC')"
    [ "$5" = NULL ] || q_max="toDateTime('$5', 'UTC')"
    ch_query "INSERT INTO \`$DB\`.radio_browser_loads (kind, unit, rows, min_time, max_time, last_uuid, source_count, bytes)
              VALUES ('$1', '$2', $3, $q_min, $q_max, '$6', $7, $8)" >/dev/null
}

# rb_ledger_has <kind> <unit>
rb_ledger_has() {
    [ "$(ch_query "SELECT count() FROM \`$DB\`.radio_browser_loads FINAL WHERE kind = '$1' AND unit = '$2'")" != 0 ]
}

# rb_repair_ledger - a ledger row for every snapshot day and backup file that is in its table
# without one.
#
# The ledger is written after the unit is moved in, so a run that dies between the two leaves a
# unit loaded and unrecorded. Deciding what to load from the *table* rather than the ledger means
# that unit is never loaded twice; this puts the missing ledger row back, counted from the table, so
# the monitor's reconciliation is not left red by an interruption that did no damage.
rb_repair_ledger() {
    ch_query "INSERT INTO \`$DB\`.radio_browser_loads (kind, unit, rows, min_time, max_time, last_uuid, bytes)
        SELECT 'stations', toString(snapshot_date), count(), min(snapshot_time), max(snapshot_time), '', 0
        FROM \`$DB\`.radio_browser_stations
        WHERE toString(snapshot_date) NOT IN (SELECT unit FROM \`$DB\`.radio_browser_loads WHERE kind = 'stations')
        GROUP BY snapshot_date" >/dev/null
    ch_query "INSERT INTO \`$DB\`.radio_browser_loads (kind, unit, rows, min_time, max_time, last_uuid, bytes)
        SELECT 'backups', 'radiobrowser_stations_' || formatDateTime(backup_time, '%Y%m%d_%H%i%S', 'UTC') || '.json.gz',
               count(), backup_time, backup_time, '', 0
        FROM \`$DB\`.radio_browser_backups
        WHERE 'radiobrowser_stations_' || formatDateTime(backup_time, '%Y%m%d_%H%i%S', 'UTC') || '.json.gz'
              NOT IN (SELECT unit FROM \`$DB\`.radio_browser_loads WHERE kind = 'backups')
        GROUP BY backup_time" >/dev/null
}

# rb_stats - the API's own counts, as "<stations incl. broken> <clicks in the last day>".
rb_stats() {
    local f="$WORK_DIR/stats.json"
    rb_get "https://$(rb_server)/json/stats" "$f"
    python3 -I -c '
import json, sys
s = json.load(open(sys.argv[1]))
print(int(s["stations"]) + int(s["stations_broken"]), int(s["clicks_last_day"]))' "$f"
}

# rb_load_paged <kind> <endpoint> <cursor param> <uuid field> <table> <time column> <select fn> <from start: 0|1>
# One run of one of the three logs: page it from the last cursor, insert everything into its
# ReplacingMergeTree, record the run.
rb_load_paged() {
    local kind="$1" ep="$2" param="$3" field="$4" table="$5" tcol="$6" sel="$7" from_start="$8"
    local dir="$WORK_DIR/$kind" cursor="" unit rows bytes qid ins last mn mx src=NULL
    unit="$(date -u +%FT%TZ)"
    if [ "$from_start" = 0 ]; then
        cursor="$(ch_query "SELECT argMax(last_uuid, loaded_at) FROM \`$DB\`.radio_browser_loads FINAL
                            WHERE kind = '$kind' AND last_uuid != ''")"
    fi
    if [ "$kind" = clicks ]; then src="$(rb_stats | cut -d' ' -f2)"; fi
    rb_page "$ep" "$param" "$field" "$cursor" "$dir"
    rows="$(cat "$dir/rows")"; last="$(cat "$dir/last_uuid")"
    if [ "$rows" = 0 ]; then
        rb_ledger "$kind" "$unit" 0 NULL NULL "$last" "$src" 0
        rm -rf "$dir"; return 0
    fi
    bytes="$(cat "$dir"/*.json | wc -c)"
    # A pure function of the unit, so that a re-run of the same unit could find these parts again;
    # the table is Replacing on the uuid, so the undo is for tidiness rather than correctness.
    qid="radio_browser-$kind-${unit//[^0-9]/}"
    INSERT_QUERY_ID="$qid" ch_insert_local "$table" "$($sel "$dir")" \
        || { drop_parts_of "$table" "$qid"; die "$kind: the insert failed"; }
    ins="$(inserted_rows "$qid")"
    [ "$ins" = "$rows" ] || { drop_parts_of "$table" "$qid"; die "$kind: fetched $rows rows but inserted $ins"; }
    # Tab-separated on purpose: a DateTime has a space in it, and a plain `read` split the first
    # one in half and filed "21:40:40<TAB>2026-11-27 23:58:04" as the maximum.
    IFS=$'\t' read -r mn mx < <(ch_local --query "SELECT min(t), max(t) FROM (SELECT $tcol AS t FROM ($($sel "$dir"))) FORMAT TSV")
    rb_ledger "$kind" "$unit" "$rows" "$mn" "$mx" "$last" "$src" "$bytes"
    rm -rf "$dir"
    log "$kind: $(printf "%'d" "$rows") rows, $mn .. $mx"
}

# rb_daily_due <kind> - true unless a run of <kind> is already recorded today (UTC).
rb_daily_due() {
    [ "${RB_FORCE_DAILY:-0}" = 1 ] && return 0
    [ "$(ch_query "SELECT count() FROM \`$DB\`.radio_browser_loads FINAL
                   WHERE kind = '$1' AND toDate(loaded_at) = toDate(now(), 'UTC')")" = 0 ]
}

# rb_load_stations - today's snapshot of the whole directory, unless it is already in the table.
#
# In pages of 10,000 ordered by stationuuid rather than in the one request the API allows. The
# single request is 62 MB that the server takes from thirty seconds to three minutes to build, and
# the proxy in front of it gives up with a 502 on some of them: four in a row on 2026-11-28 before
# the fifth went through. Six pages take about two seconds each. The cost is that the snapshot is
# not one instant: a station added or deleted during those twelve seconds can shift a page
# boundary by one, which LIMIT 1 BY in the select absorbs for a duplicate and which can, rarely,
# lose one station for the day.
rb_load_stations() {
    local t day dir="$WORK_DIR/stations" f s qid rows src bytes uniq i=0 n
    t="$(date -u '+%F %T')"; day="${t% *}"
    if [ "$(ch_query "SELECT count() FROM \`$DB\`.radio_browser_stations WHERE snapshot_date = toDate('$day')")" != 0 ]; then
        log "stations: the $day snapshot is already loaded"; return 0
    fi
    src="$(rb_stats | cut -d' ' -f1)"
    log "stations: fetching the full list ($src stations by /json/stats)"
    rm -rf "$dir"; mkdir -p "$dir"
    while :; do
        f="$dir/$(printf %05d "$i").json"
        rb_get "https://$(rb_server)/json/stations?limit=$RB_PAGE&offset=$((i * RB_PAGE))&hidebroken=false&order=stationuuid" "$f"
        read -r n _ < <(rb_page_info "$f" stationuuid) || die "stations: page $i is not a JSON array"
        i=$((i + 1))
        [ "$n" -ge "$RB_PAGE" ] || break
        [ "$i" -lt 100 ] || die "stations: more than a million stations; the offset is being ignored"
        sleep 1
    done
    f="$dir/*.json"
    bytes="$(cat "$dir"/*.json | wc -c)"
    s="$(create_staging radio_browser_stations radio_browser_stations_stage)"
    qid="radio_browser-stations-${day//-/}"
    INSERT_QUERY_ID="$qid" ch_insert_local "$s" "$(rb_stations_select "$f" "$t")" \
        || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; die "stations: the insert failed"; }
    rows="$(inserted_rows "$qid")"
    uniq="$(ch_query "SELECT uniqExact(stationuuid) FROM \`$DB\`.\`$s\`")"
    # Against the server's own count, taken a minute earlier. Stations are added and deleted all
    # the time, so not equal - but a list that is short by more than a few percent is a truncated
    # response or a broken parse, and must not become a day of the time series.
    if [ "${rows:-0}" -lt $((src * 97 / 100)) ] || [ "${rows:-0}" -gt $((src * 103 / 100)) ] || [ "$uniq" != "$rows" ]; then
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"
        die "stations: staged ${rows:-0} rows ($uniq distinct) against $src by /json/stats; not loading the day"
    fi
    append_from_staging radio_browser_stations "$s"
    rb_ledger stations "$day" "$rows" "$t" "$t" "" "$src" "$bytes"
    rm -rf "$dir"
    log "stations: $day, $(printf "%'d" "$rows") stations"
}

# rb_backup_list - the backup files the site lists, oldest first. Dies on an empty or short
# listing: a blocked listing must not look like "nothing new".
rb_backup_list() {
    local html="$WORK_DIR/backups.html" n
    rb_get "$RB_BACKUPS_URL" "$html"
    grep -oE 'radiobrowser_stations_[0-9]{8}_[0-9]{6}\.json\.gz' "$html" | sort -u > "$WORK_DIR/backups.list"
    n="$(wc -l < "$WORK_DIR/backups.list")"
    # 90 files are kept; a handful of days are missing (2026-09-03, for one).
    [ "$n" -ge 30 ] || die "backups: the listing has $n files, expected about 90"
    cat "$WORK_DIR/backups.list"
}

# rb_load_backups - every listed backup file not yet in the table, one at a time.
rb_load_backups() {
    local f name t have s qid rows uniq bytes n=0 pending
    have="$WORK_DIR/backups.have"
    ch_query "SELECT DISTINCT 'radiobrowser_stations_' || formatDateTime(backup_time, '%Y%m%d_%H%i%S', 'UTC') || '.json.gz'
              FROM \`$DB\`.radio_browser_backups" > "$have"
    # Not in a pipeline: a `die` in the listing must end the run, and in a pipeline it would only
    # end the subshell, leaving an empty list that looks like "nothing new".
    rb_backup_list >/dev/null
    # `grep -v -f <empty file>` prints every line, which is what an empty table should mean.
    pending="$(grep -vxF -f "$have" "$WORK_DIR/backups.list" || true)"
    log "backups: $(grep -c . <<<"$pending" || true) file(s) to load"
    for name in $pending; do
        if [ "$RB_BACKUPS_LIMIT" -gt 0 ] && [ "$n" -ge "$RB_BACKUPS_LIMIT" ]; then
            warn "backups: stopping after $n file(s) (RB_BACKUPS_LIMIT)"; break
        fi
        t="$(sed -E 's/^radiobrowser_stations_([0-9]{4})([0-9]{2})([0-9]{2})_([0-9]{2})([0-9]{2})([0-9]{2}).*/\1-\2-\3 \4:\5:\6/' <<<"$name")"
        f="$WORK_DIR/backups/$name"
        mkdir -p "$WORK_DIR/backups"
        rb_get "$RB_BACKUPS_URL$name" "$f"
        bytes="$(stat -c %s "$f")"
        s="$(create_staging radio_browser_backups radio_browser_backups_stage)"
        qid="radio_browser-backup-${name//[^0-9]/}"
        INSERT_QUERY_ID="$qid" ch_insert_local "$s" "$(rb_backup_select "$f" "$t")" \
            || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; die "backups: $name did not load"; }
        rows="$(inserted_rows "$qid")"
        uniq="$(ch_query "SELECT uniqExact(stationuuid) FROM \`$DB\`.\`$s\`")"
        # Every file so far holds 53,000-54,000 stations. Far fewer is a truncated download.
        if [ "${rows:-0}" -lt 40000 ] || [ "$uniq" != "$rows" ]; then
            ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"
            die "backups: $name staged ${rows:-0} rows ($uniq distinct); not loading it"
        fi
        append_from_staging radio_browser_backups "$s"
        rb_ledger backups "$name" "$rows" "$t" "$t" "" NULL "$bytes"
        rm -f "$f"
        n=$((n + 1))
        log "backups: $name, $(printf "%'d" "$rows") stations"
    done
}

# rb_run - everything that is due. The perishable first: clicks are gone after 24 hours, checks
# after 14 days, and the rest waits for the next run if a refusing server stops this one.
rb_run() {
    # Once, in this shell, so that every later $(rb_server) reuses the answer.
    rb_server >/dev/null
    rb_repair_ledger
    rb_load_paged clicks clicks lastclickuuid clickuuid radio_browser_clicks click_time rb_clicks_select 0
    rb_load_paged changes stations/changed lastchangeuuid changeuuid radio_browser_changes lastchangetime rb_changes_select 0
    # The check log is not ordered by time in a way a cursor can follow (a page of 2026-11-28 ran
    # from 11-27 08:44 to 11-28 22:01 after pages of two and a half hours each), so it is read whole,
    # once a day: eleven pages, 75 MB, against a fourteen-day retention.
    if rb_daily_due checks; then
        rb_load_paged checks checks lastcheckuuid checkuuid radio_browser_checks check_time rb_checks_select 1
    else
        log "checks: already fetched today"
    fi
    rb_load_stations
    rb_load_backups
}
