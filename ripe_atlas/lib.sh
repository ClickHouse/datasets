# RIPE Atlas, from the parts of it that are published in bulk.
#
#   https://ftp.ripe.net/ripe/atlas/probes/archive/<y>/<m>/<YYYYMMDD>.json.bz2     2014-03 ->
#   https://ftp.ripe.net/ripe/atlas/measurements/<y>/meta-<YYYYMMDD>.txt.bz2       2015 ->
#   https://ftp.ripe.net/ripe/atlas/anchors/archive/<y>/<m>/<YYYYMMDD>_mesh_*.parquet   2025 ->
#   https://data-store.ripe.net/datasets/atlas-daily-dumps/<YYYY-MM-DD>/connection-*.bz2
#
# The measurement *results* are not loaded. They are not published in bulk at all: the only route
# to them is the REST API, which served 5 MB in 60 seconds when measured here - about 83 KB/s. The
# built-in measurements alone produce on the order of a hundred million results a day, so a
# backfill at that rate is years of continuous requests against a public service that asks people
# not to do exactly that. The README says how to fetch the ones you actually want; this dataset is
# the catalogue and the vantage points, which is what tells you which ones to ask for.
#
# The connection dumps have about a thirty-day retention, so that table accumulates from the day it
# was first loaded and cannot be backfilled past it.

ATLAS_FTP="${ATLAS_FTP:-https://ftp.ripe.net/ripe/atlas}"
ATLAS_DUMPS="${ATLAS_DUMPS:-https://data-store.ripe.net/datasets/atlas-daily-dumps}"
ATLAS_KINDS="${ATLAS_KINDS:-connections anchors measurements probes}"
# Four at a time against RIPE's FTP. It is a public service run for the community and nothing here
# is urgent; the backfill is ~4,300 days and will take as long as it takes.
ATLAS_JOBS="${ATLAS_JOBS:-4}"
ATLAS_CURL=(curl -sS --fail --retry 5 --retry-delay 3 --max-time 900 -L)

atlas_listing() {
    local url="$1"
    local cache="$STATE_DIR/listing/$(echo "$url" | tr -c 'a-zA-Z0-9' '-').html"
    mkdir -p "$STATE_DIR/listing"
    local ttl=2592000
    case "$url" in *"$(date -u +%Y/%m)"*|*"$(date -u +%Y)/"|"$ATLAS_DUMPS/") ttl=3600 ;; esac
    if [ ! -s "$cache" ] || [ "$(( $(date +%s) - $(stat -c %Y "$cache") ))" -gt "$ttl" ]; then
        "${ATLAS_CURL[@]}" "$url" -o "$cache.tmp" 2>/dev/null || return 1
        mv "$cache.tmp" "$cache"
    fi
    cat "$cache"
}

# atlas_units <kind> - the units of work, oldest first.
atlas_units() {
    local kind="$1" y m
    case "$kind" in
        probes|anchors)
            local root="$ATLAS_FTP/probes/archive"
            [ "$kind" = probes ] || root="$ATLAS_FTP/anchors/archive"
            for y in $(atlas_listing "$root/" | grep -oE 'href="[0-9]{4}/"' | grep -oE '[0-9]{4}' | sort -u || true); do
                for m in $(atlas_listing "$root/$y/" | grep -oE 'href="[0-9]{2}/"' | grep -oE '[0-9]{2}' | sort -u || true); do
                    atlas_listing "$root/$y/$m/" | grep -oE '[0-9]{8}' | sort -u || true
                done
            done ;;
        measurements)
            for y in $(atlas_listing "$ATLAS_FTP/measurements/" | grep -oE 'href="[0-9]{4}/"' | grep -oE '[0-9]{4}' | sort -u || true); do
                atlas_listing "$ATLAS_FTP/measurements/$y/" | grep -oE 'meta-[0-9]{8}\.txt\.bz2' \
                    | grep -oE '[0-9]{8}' | sort -u || true
            done ;;
        connections)
            # One unit is a day, which is 24 hourly files. Only ~30 days are ever available.
            local d
            for d in $(atlas_listing "$ATLAS_DUMPS/" | grep -oE 'href="[0-9]{4}-[0-9]{2}-[0-9]{2}/"' \
                       | grep -oE '[0-9]{4}-[0-9]{2}-[0-9]{2}' | sort -u || true); do
                echo "${d//-/}"
            done ;;
    esac
}

atlas_ledger_has() {
    [ "$(ch_query "SELECT count() FROM \`$DB\`.atlas_files FINAL WHERE kind = '$1' AND stem = '$2'" 2>/dev/null || echo 0)" != 0 ]
}
atlas_ledger_write() {
    ch_query "INSERT INTO \`$DB\`.atlas_files (kind, stem, rows_loaded) VALUES ('$1', '$2', $3)" >/dev/null
}

# Every output column is aliased to its target name: ch_insert_local moves rows as FORMAT Native,
# which matches by *name*, and an unaliased expression matches nothing while exiting zero.

atlas_load_probes() {
    local day="$1"
    local y="${day:0:4}" m="${day:4:2}" f="$WORK_DIR/probes-$day.json.bz2"
    "${ATLAS_CURL[@]}" "$ATLAS_FTP/probes/archive/$y/$m/$day.json.bz2" -o "$f" 2>/dev/null \
        || { warn "probes $day: not fetched"; return 1; }

    # The file is one object with an "objects" array, so the array is exploded in SQL rather than
    # read as JSONEachRow - and each element is kept as raw JSON so a field added in a later year
    # cannot change the inferred structure of an earlier one.
    local qid="atlas-probes-$day"
    if ! INSERT_QUERY_ID="$qid" ch_insert_local atlas_probes "
        SELECT toUInt32(JSONExtractUInt(o, 'id')) AS id,
               toDate(parseDateTimeBestEffortOrZero('$day')) AS snapshot_date,
               if(JSONExtractString(o, 'address_v4') = '', NULL, toIPv4OrNull(JSONExtractString(o, 'address_v4'))) AS address_v4,
               if(JSONExtractString(o, 'address_v6') = '', NULL, toIPv6OrNull(JSONExtractString(o, 'address_v6'))) AS address_v6,
               if(JSONHas(o, 'asn_v4') AND JSONType(o, 'asn_v4') != 'Null', toNullable(toUInt32(JSONExtractUInt(o, 'asn_v4'))), NULL) AS asn_v4,
               if(JSONHas(o, 'asn_v6') AND JSONType(o, 'asn_v6') != 'Null', toNullable(toUInt32(JSONExtractUInt(o, 'asn_v6'))), NULL) AS asn_v6,
               JSONExtractString(o, 'prefix_v4') AS prefix_v4,
               JSONExtractString(o, 'prefix_v6') AS prefix_v6,
               JSONExtractString(o, 'country_code') AS country_code,
               if(JSONType(o, 'latitude') = 'Null', NULL, JSONExtractFloat(o, 'latitude')) AS latitude,
               if(JSONType(o, 'longitude') = 'Null', NULL, JSONExtractFloat(o, 'longitude')) AS longitude,
               JSONExtractBool(o, 'is_anchor') AS is_anchor,
               JSONExtractBool(o, 'is_public') AS is_public,
               toUInt8(JSONExtractUInt(o, 'status')) AS status,
               JSONExtractString(o, 'status_name') AS status_name,
               if(JSONExtractUInt(o, 'status_since') = 0, NULL, toDateTime(JSONExtractUInt(o, 'status_since'))) AS status_since,
               if(JSONExtractUInt(o, 'first_connected') = 0, NULL, toDateTime(JSONExtractUInt(o, 'first_connected'))) AS first_connected,
               JSONExtractUInt(o, 'total_uptime') AS total_uptime,
               JSONExtract(o, 'tags', 'Array(String)') AS tags
        FROM (SELECT arrayJoin(JSONExtractArrayRaw(line, 'objects')) AS o
              FROM file('$f', LineAsString))"; then
        warn "probes $day: insert failed"; drop_parts_of atlas_probes "$qid"; rm -f "$f"; return 1
    fi
    local rows; rows="$(inserted_rows "$qid")"
    atlas_ledger_write probes "$day" "$rows"
    rm -f "$f"
    log "probes $day: $(printf "%'d" "$rows") probes"
}

atlas_load_measurements() {
    local day="$1"
    local y="${day:0:4}" f="$WORK_DIR/meta-$day.txt.bz2"
    "${ATLAS_CURL[@]}" "$ATLAS_FTP/measurements/$y/meta-$day.txt.bz2" -o "$f" 2>/dev/null \
        || { warn "measurements $day: not fetched"; return 1; }

    # Anything a previous attempt at this day left behind goes first.
    #
    # A day is pending when atlas_files has no row for it, and the row is written after the
    # insert - so an insert that lands and then loses the writer before the ledger write leaves
    # rows nobody will ever count and a day that is still pending. The next run loads it again,
    # on top of itself, into a plain MergeTree. 44 days of atlas_measurements had no ledger row
    # on 2026-11-14, 1,186,113,794 rows of them, and four more had been loaded exactly twice.
    #
    # drop_parts_of and not a DELETE, because the sort key is (msm_id, snapshot_date) and
    # snapshot_date leads nothing: a delete by day reads all 4.8 billion rows. The query id is
    # a pure function of the day, so the parts of a previous attempt are named and droppable -
    # as long as they have not merged into older ones yet, which is the case for the attempt
    # that matters here, the one that was interrupted minutes or hours ago. An orphan old
    # enough to have merged has to be repaired by hand, as those 44 days were.
    local qid="atlas-measurements-$day"
    drop_parts_of atlas_measurements "$qid" 2>/dev/null || true
    if ! INSERT_QUERY_ID="$qid" ch_insert_local atlas_measurements "
        SELECT JSONExtractUInt(line, 'msm_id') AS msm_id,
               toDate(parseDateTimeBestEffortOrZero('$day')) AS snapshot_date,
               JSONExtractString(line, 'type', 'name') AS type,
               toUInt8(JSONExtractUInt(line, 'af')) AS af,
               JSONExtractString(line, 'description') AS description,
               JSONExtractString(line, 'dst_addr') AS dst_addr,
               JSONExtractString(line, 'dst_name') AS dst_name,
               if(JSONType(line, 'dst_asn') = 'Null', NULL, toNullable(toUInt32(JSONExtractUInt(line, 'dst_asn')))) AS dst_asn,
               JSONExtract(line, 'resolved_ips', 'Array(String)') AS resolved_ips,
               JSONExtractBool(line, 'resolve_on_probe') AS resolve_on_probe,
               if(JSONType(line, 'interval') = 'Null', NULL, toNullable(toUInt32(JSONExtractUInt(line, 'interval')))) AS interval_seconds,
               if(JSONType(line, 'packets') = 'Null', NULL, toNullable(toUInt32(JSONExtractUInt(line, 'packets')))) AS packets,
               JSONExtractBool(line, 'is_oneoff') AS is_oneoff,
               JSONExtractBool(line, 'is_public') AS is_public,
               if(JSONType(line, 'participant_count') = 'Null', NULL, toNullable(toUInt32(JSONExtractUInt(line, 'participant_count')))) AS participant_count,
               toUInt8(JSONExtractUInt(line, 'status', 'id')) AS status_id,
               JSONExtractString(line, 'status', 'name') AS status_name,
               if(JSONType(line, 'all_scheduling_requests_fulfilled') = 'Null', NULL,
                  toNullable(JSONExtractBool(line, 'all_scheduling_requests_fulfilled'))) AS all_scheduling_requests_fulfilled,
               if(JSONExtractUInt(line, 'creation_time') = 0, NULL, toDateTime(JSONExtractUInt(line, 'creation_time'))) AS creation_time,
               if(JSONExtractUInt(line, 'start_time') = 0, NULL, toDateTime(JSONExtractUInt(line, 'start_time'))) AS start_time,
               -- Atlas writes 2147126400 - the end of 32-bit time - for 'no end'. Kept as the
               -- source wrote it rather than nulled, because it is a real convention a reader will
               -- meet again in the API.
               if(JSONExtractUInt(line, 'stop_time') = 0, NULL, toDateTime(JSONExtractUInt(line, 'stop_time'))) AS stop_time,
               JSONExtract(line, 'tags', 'Array(String)') AS tags
        FROM file('$f', LineAsString) WHERE line LIKE '{%'"; then
        warn "measurements $day: insert failed"; drop_parts_of atlas_measurements "$qid"; rm -f "$f"; return 1
    fi
    local rows; rows="$(inserted_rows "$qid")"
    atlas_ledger_write measurements "$day" "$rows"
    rm -f "$f"
    log "measurements $day: $(printf "%'d" "$rows") measurements"
}

# The anchor files are two Parquets a day. Coordinates arrive in radians and are converted here.
atlas_load_anchors() {
    local day="$1"
    local y="${day:0:4}" m="${day:4:2}" base="$ATLAS_FTP/anchors/archive"
    local fa="$WORK_DIR/anchors-$day.parquet" fm="$WORK_DIR/anchor-msm-$day.parquet"
    local total=0 rows
    "${ATLAS_CURL[@]}" "$base/$y/$m/${day}_mesh_metadata.parquet" -o "$fa" 2>/dev/null \
        || { warn "anchors $day: not fetched"; return 1; }
    "${ATLAS_CURL[@]}" "$base/$y/$m/${day}_mesh_measurements_metadata.parquet" -o "$fm" 2>/dev/null || rm -f "$fm"

    local qid="atlas-anchors-$day"
    if ! INSERT_QUERY_ID="$qid" ch_insert_local atlas_anchors "
        SELECT toUInt32(prb_id) AS probe_id,
               toDate(parseDateTimeBestEffortOrZero('$day')) AS snapshot_date,
               fqdn, cc AS country,
               lat * 180 / pi() AS latitude, lon * 180 / pi() AS longitude,
               toUInt32OrNull(toString(as_v4)) AS asn_v4, toUInt32OrNull(toString(as_v6)) AS asn_v6
        FROM file('$fa', Parquet)"; then
        warn "anchors $day: insert failed"; drop_parts_of atlas_anchors "$qid"; rm -f "$fa" "$fm"; return 1
    fi
    total="$(inserted_rows "$qid")"

    if [ -s "$fm" ]; then
        local qidm="atlas-anchor-msm-$day"
        if ! INSERT_QUERY_ID="$qidm" ch_insert_local atlas_anchor_measurements "
            SELECT toUInt64(msm_id) AS msm_id, toUInt32(prb_id) AS probe_id,
                   toDate(parseDateTimeBestEffortOrZero('$day')) AS snapshot_date,
                   type, msm_status, fqdn, cc AS country,
                   lat * 180 / pi() AS latitude, lon * 180 / pi() AS longitude,
                   toUInt32OrNull(toString(as_v4)) AS asn_v4, toUInt32OrNull(toString(as_v6)) AS asn_v6
            FROM file('$fm', Parquet)"; then
            warn "anchors $day: mesh measurements failed"
            drop_parts_of atlas_anchor_measurements "$qidm"
            drop_parts_of atlas_anchors "$qid"
            rm -f "$fa" "$fm"; return 1
        fi
        rows="$(inserted_rows "$qidm")"
        total=$((total + rows))
    fi
    atlas_ledger_write anchors "$day" "$total"
    rm -f "$fa" "$fm"
    log "anchors $day: $(printf "%'d" "$total") rows"
}

# A day of connection events is 24 hourly files, read together in one insert.
atlas_load_connections() {
    local day="$1"
    local iso="${day:0:4}-${day:4:2}-${day:6:2}"
    local dir="$WORK_DIR/conn-$day" h n=0
    rm -rf "$dir"; mkdir -p "$dir"
    for h in $(seq -w 0 23); do
        "${ATLAS_CURL[@]}" "$ATLAS_DUMPS/$iso/connection-${iso}T${h}00.bz2" -o "$dir/$h.bz2" 2>/dev/null \
            && n=$((n + 1)) || rm -f "$dir/$h.bz2"
    done
    [ "$n" -gt 0 ] || { rm -rf "$dir"; warn "connections $day: nothing published"; return 1; }

    local qid="atlas-connections-$day"
    if ! INSERT_QUERY_ID="$qid" ch_insert_local atlas_connections "
        SELECT toDateTime(JSONExtractUInt(line, 'timestamp')) AS timestamp,
               toUInt32(JSONExtractUInt(line, 'prb_id')) AS prb_id,
               JSONExtractString(line, 'event')::Enum8('connect' = 1, 'disconnect' = 2) AS event,
               if(JSONType(line, 'asn') = 'Null', NULL, toNullable(toUInt32(JSONExtractUInt(line, 'asn')))) AS asn,
               JSONExtractString(line, 'prefix') AS prefix,
               JSONExtractString(line, 'controller') AS controller,
               toUInt32(JSONExtractUInt(line, 'msm_id')) AS msm_id
        FROM file('$dir/*.bz2', LineAsString)
        WHERE JSONExtractString(line, 'type') = 'connection'"; then
        warn "connections $day: insert failed"; drop_parts_of atlas_connections "$qid"; rm -rf "$dir"; return 1
    fi
    local rows; rows="$(inserted_rows "$qid")"
    atlas_ledger_write connections "$day" "$rows"
    rm -rf "$dir"
    log "connections $day: $n hour(s), $(printf "%'d" "$rows") events"
}

atlas_load_unit() {
    case "$1" in
        probes)       atlas_load_probes "$2" ;;
        measurements) atlas_load_measurements "$2" ;;
        anchors)      atlas_load_anchors "$2" ;;
        connections)  atlas_load_connections "$2" ;;
        *) die "unknown kind: $1" ;;
    esac
}
