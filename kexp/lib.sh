# KEXP 90.3 FM Seattle, from its public API: https://api.kexp.org/v2/
#
# Five endpoints. `plays` is the playlist - every song and every airbreak since 31 December 2000,
# about three million of them - and the other four describe it: `shows` (one DJ shift each, about
# 68,000), `hosts`, `programs` and `timeslots` (a hundred, forty and sixty rows).
#
# The plays endpoint gives no count and its offset paging stops at 2,649,775 rows whichever way
# it is sorted, so it is read one UTC day per request, and a month of days is the unit of work.
# fetch.py says why at length. The month is the unit because it is what the ledger records and
# what the monitor reconciles; at about 31 requests and a minute of wall time it is small enough
# that an interrupted one costs nothing to repeat.
#
# Idempotency comes from the table rather than the loader: kexp_plays is a ReplacingMergeTree on
# the play id, so loading a month that is already there - after a crash between the insert and the
# ledger row, or on the daily reload of the current month - replaces each play with its newer
# version instead of adding a second one. No staging, no drop_parts_of.
#
# Politeness: KEXP asks nothing of API users that we could find, and publishes no rate limit. Two
# months in flight means two requests at a time, each of which the API takes one to three seconds
# to answer. A request that still fails after two minutes of backoff stops the whole run.

KEXP_API="${KEXP_API:-https://api.kexp.org/v2}"
export KEXP_API
export KEXP_UA="${KEXP_UA:-ClickHouse-datasets/1.0 (+https://github.com/ClickHouse/datasets)}"
KEXP_JOBS="${KEXP_JOBS:-2}"
# The first month with plays. The earliest the API has is 2000-12-31T17:15:17-08:00, which is
# 01:15 UTC on 1 January 2001; kexp_check_start asserts that nothing earlier has appeared.
KEXP_FIRST_MONTH="${KEXP_FIRST_MONTH:-2001-01}"
# How many plays of one month may vanish from the API between two loads before the loader stops
# believing the API rather than deleting them. Deletions are real but rare; a month that comes back
# a few hundred short is far more likely a partial answer than a purge.
KEXP_MAX_VANISHED="${KEXP_MAX_VANISHED:-200}"

KEXP_BLOCK_MARKER="$STATE_DIR/blocked"

# The plays as fetch.py writes them: the API's own JSON, one object per line. Every column is read
# under the name the API gives it and converted below; JSONEachRow matches by name and fills a
# missing key with the default, which is right for an airbreak (it has no song) and is why the
# monitor checks that trackplays do have artists.
KEXP_PLAY_STRUCTURE='id UInt32, airdate String, show Nullable(UInt32), play_type String, artist String, song String, album String, artist_ids Array(String), recording_id String, track_id String, release_id String, release_group_id String, labels Array(String), label_ids Array(String), release_date String, rotation_status String, is_local Nullable(Bool), is_request Nullable(Bool), is_live Nullable(Bool), comment String, image_uri String, thumbnail_uri String, location Nullable(UInt16), location_name String'

# kexp_play_select <ndjson> <fetched_at, 'YYYY-MM-DD hh:mm:ss.sss' UTC>
#
# The output names are the table's, checked against kexp_plays.sql by kexp_check_columns: a Native
# insert drops a column whose name the table does not have, in silence.
#
# The ids are converted with toUUIDOrNull and the arrays filtered to what parses. That would hide a
# malformed id, so the select also counts them, and kexp_load_month refuses a month in which any id
# failed - in the 2026-11-28 samples none did.
kexp_play_select() {
    local f="$1" t="$2"
    cat <<SQL
SELECT
    id,
    parseDateTime64BestEffort(airdate, 6, 'America/Los_Angeles') AS airdate,
    ifNull(show, 0) AS show_id,
    play_type,
    artist, song, album,
    arrayMap(x -> toUUID(x), arrayFilter(x -> x != '', artist_ids)) AS artist_ids,
    toUUIDOrNull(recording_id) AS recording_id,
    toUUIDOrNull(track_id) AS track_id,
    toUUIDOrNull(release_id) AS release_id,
    toUUIDOrNull(release_group_id) AS release_group_id,
    labels,
    arrayMap(x -> toUUID(x), arrayFilter(x -> x != '', label_ids)) AS label_ids,
    toDate32OrNull(release_date) AS release_date,
    rotation_status,
    ifNull(is_local, false) AS is_local,
    ifNull(is_request, false) AS is_request,
    ifNull(is_live, false) AS is_live,
    comment, image_uri, thumbnail_uri,
    ifNull(location, 0) AS location,
    location_name,
    toDateTime64('$t', 3, 'UTC') AS fetched_at,
    0 AS is_deleted
FROM file('$f', JSONEachRow, '$KEXP_PLAY_STRUCTURE')
SQL
}

# kexp_bad_ids <ndjson> - how many non-empty MusicBrainz ids in the file would not parse as UUIDs.
# toUUIDOrNull would turn each into a silent NULL; arrays use toUUID and would fail the insert, but
# counting them here first gives a message that says what is wrong.
kexp_bad_ids() {
    ch_local --query "
        SELECT countIf(x != '' AND toUUIDOrNull(x) IS NULL)
        FROM (SELECT arrayJoin(arrayConcat([recording_id, track_id, release_id, release_group_id],
                                           artist_ids, label_ids)) AS x
              FROM file('$1', JSONEachRow, '$KEXP_PLAY_STRUCTURE'))"
}

# kexp_check_columns - every output column of the play select is a column of kexp_plays, and the
# other way round. Cheap, and the alternative is learning it from an empty column after the load.
kexp_check_columns() {
    local f="$WORK_DIR/empty.ndjson" got want
    : > "$f"
    got="$(ch_local --query "DESCRIBE ($(kexp_play_select "$f" '2000-01-01 00:00:00.000'))" | cut -f1 | sort | tr '\n' ' ')"
    want="$(ch_query "SELECT name FROM system.columns WHERE database = '$DB' AND table = 'kexp_plays'" | sort | tr '\n' ' ')"
    [ "$got" = "$want" ] || die "the play select and kexp_plays disagree on columns: select [$got] table [$want]"
}

# kexp_check_start - the API has nothing before KEXP_FIRST_MONTH. If it ever does (an archive
# restored, a correction to the first night), the month list below would silently miss it.
kexp_check_start() {
    local first
    first="$(curl -sS --fail --retry 3 --max-time 120 -A "$KEXP_UA" \
        "$KEXP_API/plays/?limit=1&ordering=airdate" | jq -r '.results[0].airdate')" \
        || die "could not ask the API for its earliest play"
    [ -n "$first" ] && [ "$first" != null ] || die "the API returned no earliest play"
    local first_utc
    first_utc="$(date -u -d "$first" +%Y-%m)"
    [[ "$first_utc" > "$KEXP_FIRST_MONTH" || "$first_utc" = "$KEXP_FIRST_MONTH" ]] \
        || die "the API now has plays from $first ($first_utc UTC), before KEXP_FIRST_MONTH=$KEXP_FIRST_MONTH"
}

# kexp_months - every month from KEXP_FIRST_MONTH to the current UTC month, oldest first.
kexp_months() {
    local m="$KEXP_FIRST_MONTH" last
    last="$(date -u +%Y-%m)"
    while [[ "$m" < "$last" || "$m" = "$last" ]]; do
        echo "$m"
        m="$(date -u -d "$m-01 +1 month" +%Y-%m)"
    done
}

# kexp_insert_plays <ndjson> <fetched_at> <query id> - prints the rows written.
kexp_insert_plays() {
    local f="$1" t="$2" qid="$3"
    INSERT_QUERY_ID="$qid" ch_insert_local kexp_plays "$(kexp_play_select "$f" "$t")" \
        || return 1
    inserted_rows "$qid"
}

# kexp_load_month <YYYY-MM>
#
# 1. Read the month from the API, a day per request (fetch.py).
# 2. Insert all of it with one fetched_at. The ReplacingMergeTree makes this a replace for any play
#    already there.
# 3. Whatever the table still holds for the month at an older fetched_at is a play the API did not
#    return this time. Each one is asked for by id: a 404 is a deletion and gets a tombstone; a 200
#    is a play whose airdate was edited into another month, which gets its new version inserted and
#    that month queued for reload so its own ledger row is right again.
# 4. The ledger row, last. If the run dies before it, the month is pending and step 2 makes the
#    repeat harmless.
kexp_load_month() {
    local m="$1" start end f t qid summary rows requests written bad
    [ ! -e "$KEXP_BLOCK_MARKER" ] || { log "$m: skipped, the API stopped answering earlier in this run"; return 1; }
    start="$m-01"
    end="$(date -u -d "$start +1 month" +%F)"
    f="$WORK_DIR/plays-$m.ndjson"
    # One clock reading for both: the version every row of this load carries, and the name of its
    # insert, so a log line leads to its rows.
    local d tm stamp
    read -r d tm stamp < <(date -u +'%F %T.%3N %Y%m%dT%H%M%S%3N')
    t="$d $tm"

    local rc=0
    summary="$(python3 -I "$DATASET_DIR/fetch.py" plays "$start" "$end" "$f")" || rc=$?
    case "$rc" in
        0) ;;
        3) touch "$KEXP_BLOCK_MARKER"; warn "$m: the API stopped answering; stopping the run"; return 1 ;;
        4) touch "$KEXP_BLOCK_MARKER"; warn "$m: the API's records have changed shape; stopping the run"; return 1 ;;
        *) touch "$KEXP_BLOCK_MARKER"; warn "$m: fetch.py failed ($rc); stopping the run"; return 1 ;;
    esac
    rows="$(jq -r .rows <<<"$summary")"
    requests="$(jq -r .requests <<<"$summary")"
    [ "$rows" = "$(wc -l < "$f")" ] || { touch "$KEXP_BLOCK_MARKER"; warn "$m: fetch.py says $rows rows and wrote $(wc -l < "$f")"; return 1; }

    if [ "$rows" -gt 0 ]; then
        bad="$(kexp_bad_ids "$f")"
        [ "$bad" = 0 ] || { touch "$KEXP_BLOCK_MARKER"; warn "$m: $bad MusicBrainz ids that are not UUIDs; not loading"; return 1; }
        qid="kexp-plays-$m-$stamp"
        written="$(kexp_insert_plays "$f" "$t" "$qid")" || { touch "$KEXP_BLOCK_MARKER"; warn "$m: insert failed"; return 1; }
        # Nothing to undo if these differ - the rows are versions of plays, and the next load of
        # the month replaces them - but nothing to record either.
        [ "$written" = "$rows" ] || { touch "$KEXP_BLOCK_MARKER"; warn "$m: read $rows plays and the insert wrote ${written:-0}"; return 1; }
    fi

    # Step 3. The window is the month in UTC, the same window fetch.py read.
    local vanished deleted=0 moved=0 id one
    mapfile -t vanished < <(ch_query "
        SELECT id FROM \`$DB\`.kexp_plays FINAL
        WHERE airdate >= toDateTime64('$start 00:00:00', 6, 'UTC')
          AND airdate <  toDateTime64('$end 00:00:00', 6, 'UTC')
          AND fetched_at < toDateTime64('$t', 3, 'UTC')
        ORDER BY id")
    if [ "${#vanished[@]}" -gt "$KEXP_MAX_VANISHED" ]; then
        touch "$KEXP_BLOCK_MARKER"
        warn "$m: ${#vanished[@]} plays in the table were not returned by the API (limit $KEXP_MAX_VANISHED); not deleting them, stopping"
        return 1
    fi
    for id in "${vanished[@]}"; do
        rc=0
        one="$(python3 -I "$DATASET_DIR/fetch.py" play "$id")" || rc=$?
        [ "$rc" = 0 ] || { touch "$KEXP_BLOCK_MARKER"; warn "$m: could not look up play $id ($rc)"; return 1; }
        if [ "$one" = 404 ]; then
            # A copy of the play's last version, newer, marked deleted. FINAL drops both.
            ch_query "INSERT INTO \`$DB\`.kexp_plays
                      SELECT * REPLACE (toDateTime64('$t', 3, 'UTC') AS fetched_at, 1 AS is_deleted)
                      FROM \`$DB\`.kexp_plays FINAL WHERE id = $id" >/dev/null
            deleted=$((deleted + 1))
        else
            printf '%s\n' "$one" > "$WORK_DIR/play-$id.ndjson"
            written="$(kexp_insert_plays "$WORK_DIR/play-$id.ndjson" "$t" "kexp-play-$id-$stamp")" \
                && [ "$written" = 1 ] || { touch "$KEXP_BLOCK_MARKER"; warn "$m: could not reinsert moved play $id"; return 1; }
            # Its new month's ledger row no longer matches the table; reload that month too.
            date -u -d "$(jq -r .airdate <<<"$one")" +%Y-%m >> "$STATE_DIR/reload-months"
            rm -f "$WORK_DIR/play-$id.ndjson"
            moved=$((moved + 1))
        fi
    done

    ch_query "INSERT INTO \`$DB\`.kexp_plays_months (month, plays, requests, deleted, moved)
              VALUES (toDate('$start'), $rows, $requests, $deleted, $moved)" >/dev/null
    rm -f "$f"
    log "$m: $(printf "%'d" "$rows") plays, $requests requests, $deleted deleted, $moved moved"
}

# kexp_load_months <month>... - the months, KEXP_JOBS at a time, then any month a moved play landed
# in. Dies if the API stopped answering, so that a block is a failed run rather than a short table.
kexp_load_months() {
    [ "$#" -gt 0 ] || die "no months to load"
    rm -f "$KEXP_BLOCK_MARKER" "$STATE_DIR/reload-months"
    log "$# month(s) to load, $KEXP_JOBS at a time"
    local ok=1
    printf '%s\n' "$@" | DATASETS_NO_LOCK=1 xargs -P "$KEXP_JOBS" -L1 "$DATASET_DIR/populate/run.sh" --unit || ok=0
    [ ! -e "$KEXP_BLOCK_MARKER" ] || die "stopped: the API refused or a month failed; see the warnings above"
    # A worker can also die without raising the marker - a `die` in a helper, a killed process.
    [ "$ok" = 1 ] || die "at least one month failed; see the log above"
    # One round of follow-up, not a loop: a moved play is rare, and a month reloaded here that
    # moves another play would only queue it for tomorrow.
    if [ -s "$STATE_DIR/reload-months" ]; then
        local again
        mapfile -t again < <(sort -u "$STATE_DIR/reload-months")
        rm -f "$STATE_DIR/reload-months"
        log "reloading ${#again[@]} month(s) that edited plays moved into: ${again[*]}"
        printf '%s\n' "${again[@]}" | DATASETS_NO_LOCK=1 xargs -P "$KEXP_JOBS" -L1 "$DATASET_DIR/populate/run.sh" --unit || ok=0
        [ ! -e "$KEXP_BLOCK_MARKER" ] && [ "$ok" = 1 ] || die "stopped during the follow-up reloads"
    fi
}

# kexp_list_select <endpoint> <ndjson> - the projection of one small endpoint onto its table.
kexp_list_select() {
    local e="$1" f="$2"
    case "$e" in
        shows) cat <<SQL
SELECT id, parseDateTime64BestEffort(start_time, 6, 'America/Los_Angeles') AS start_time,
       ifNull(program, 0) AS program_id, program_name, program_tags,
       hosts AS host_ids, host_names, tagline, image_uri, program_image_uri,
       ifNull(location, 0) AS location, location_name
FROM file('$f', JSONEachRow, 'id UInt32, start_time String, program Nullable(UInt32), program_name String, program_tags String, hosts Array(UInt32), host_names Array(String), tagline String, image_uri String, program_image_uri String, location Nullable(UInt16), location_name String')
SQL
        ;;
        hosts) cat <<SQL
SELECT id, name, ifNull(is_active, false) AS is_active, image_uri, thumbnail_uri, ifNull(location, 0) AS location
FROM file('$f', JSONEachRow, 'id UInt32, name String, is_active Nullable(Bool), image_uri String, thumbnail_uri String, location Nullable(UInt16)')
SQL
        ;;
        programs) cat <<SQL
SELECT id, name, description, tags, ifNull(is_active, false) AS is_active, image_uri, thumbnail_uri,
       ifNull(location, 0) AS location, location_name
FROM file('$f', JSONEachRow, 'id UInt32, name String, description String, tags String, is_active Nullable(Bool), image_uri String, thumbnail_uri String, location Nullable(UInt16), location_name String')
SQL
        ;;
        timeslots) cat <<SQL
SELECT id, ifNull(program, 0) AS program_id, program_name, program_tags, hosts AS host_ids, host_names,
       weekday, toDate32OrNull(start_date) AS start_date, toDate32OrNull(end_date) AS end_date,
       start_time, end_time, duration
FROM file('$f', JSONEachRow, 'id UInt32, program Nullable(UInt32), program_name String, program_tags String, hosts Array(UInt32), host_names Array(String), weekday UInt8, start_date String, end_date String, start_time String, end_time String, duration String')
SQL
        ;;
        *) die "unknown endpoint $e" ;;
    esac
}

# kexp_load_list <endpoint> - rebuild kexp_<endpoint> whole, if what was read is complete.
kexp_load_list() {
    local e="$1" t="kexp_$1" f="$WORK_DIR/$1.ndjson" summary rows count requests s qid written rc=0
    summary="$(python3 -I "$DATASET_DIR/fetch.py" list "$e" "$f")" || rc=$?
    [ "$rc" = 0 ] || die "$e: fetch.py failed ($rc)"
    rows="$(jq -r .rows <<<"$summary")"
    count="$(jq -r .count <<<"$summary")"
    requests="$(jq -r .requests <<<"$summary")"
    [[ "$count" =~ ^[0-9]+$ ]] && [ "$count" -gt 0 ] || die "$e: the API gave no count ($count)"
    # At least the count the first page gave: the read is newest first, so a row added while paging
    # repeats one (dropped by id) rather than losing one. A row deleted while paging could make it
    # one short, which is the single case this would refuse wrongly; tomorrow's run then succeeds.
    [ "$rows" -ge "$count" ] || die "$e: read $rows rows and the API counts $count; not replacing the table"

    s="$(create_staging "$t")"
    qid="kexp-$e-$(date -u +%s)"
    INSERT_QUERY_ID="$qid" ch_insert_local "$s" "$(kexp_list_select "$e" "$f")" \
        || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; die "$e: insert failed"; }
    written="$(inserted_rows "$qid")"
    [ "$written" = "$rows" ] || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; die "$e: read $rows rows and the insert wrote ${written:-0}"; }
    replace_from_staging "$t" "$s"
    ch_query "INSERT INTO \`$DB\`.kexp_lists (endpoint, source_count, rows_loaded, requests)
              VALUES ('$e', $count, $rows, $requests)" >/dev/null
    rm -f "$f"
    log "$e: $(printf "%'d" "$rows") rows (the API counts $count), $requests requests"
}

kexp_load_lists() {
    local e
    # `-`, not `:-`: KEXP_LISTS="" means none of them, which `:-` would read as all four.
    for e in ${KEXP_LISTS-hosts programs timeslots shows}; do kexp_load_list "$e"; done
}
