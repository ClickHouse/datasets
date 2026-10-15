# Ookla for Good: Speedtest global performance open data.
# https://registry.opendata.aws/speedtest-global-performance/
#
# A public, anonymous S3 bucket of Parquet, two files per quarter (fixed and mobile) since 2019Q1,
# about 15.7 GB in total. ClickHouse reads it in place with NOSIGN; nothing is downloaded.
#
# The schema grew over time. The 2019 and 2020 files carry seven columns, later ones eleven:
# tile_x, tile_y, avg_lat_down_ms and avg_lat_up_ms were all added later. Reading a glob that spans
# both would infer the schema from whichever file came first and then either lose columns or fail,
# so a unit of work is one file and its structure is declared explicitly, with
# input_format_parquet_allow_missing_columns for the ones an older file does not have.

OOKLA_BUCKET="${OOKLA_BUCKET:-https://ookla-open-data.s3.amazonaws.com}"
OOKLA_JOBS="${OOKLA_JOBS:-4}"

# ookla_units - every published file as "<type> <year> <quarter>", oldest first.
ookla_units() {
    curl -sS --fail --retry 5 --retry-delay 3 --max-time 300 \
        "$OOKLA_BUCKET/?list-type=2&prefix=parquet/performance/&max-keys=1000" \
    | grep -oE '<Key>[^<]+</Key>' | sed 's/<Key>//;s|</Key>||' \
    | sed -nE 's#.*type=([a-z]+)/year=([0-9]{4})/quarter=([1-4])/.*#\2 \3 \1#p' \
    | sort -u | awk '{print $3, $1, $2}'
}

ookla_key() { printf 'parquet/performance/type=%s/year=%s/quarter=%s/%s-%02d-01_performance_%s_tiles.parquet' \
    "$1" "$2" "$3" "$2" "$(( ($3 - 1) * 3 + 1 ))" "$1"; }

ookla_quarter_start() { printf '%s-%02d-01' "$1" "$(( ($2 - 1) * 3 + 1 ))"; }

# ookla_has_loaded_latency <year> <quarter> - avg_lat_down_ms/avg_lat_up_ms exist from 2022Q3.
# Decided from the date rather than by probing: the file is 250 MB and a DESCRIBE of it is a
# request we do not need to make 64 times to learn something the publisher documents.
ookla_has_loaded_latency() {
    [ "$1" -gt 2022 ] && return 0
    [ "$1" = 2022 ] && [ "$2" -ge 3 ] && return 0
    return 1
}

# ookla_select <type> <year> <quarter> - the SELECT, with every column aliased to its target name.
# FORMAT Native matches by name; an unaliased expression matches nothing and inserts silently.
ookla_select() {
    local type="$1" year="$2" q="$3" url lat_down lat_up
    url="$OOKLA_BUCKET/$(ookla_key "$type" "$year" "$q")"
    if ookla_has_loaded_latency "$year" "$q"; then
        lat_down="toNullable(toUInt32(avg_lat_down_ms))"; lat_up="toNullable(toUInt32(avg_lat_up_ms))"
    else
        # Not merely absent from the file - never measured. NULL, not the 0 a missing column reads as.
        lat_down="CAST(NULL AS Nullable(UInt32))"; lat_up="CAST(NULL AS Nullable(UInt32))"
    fi
    cat <<SQL
WITH extractAll(tile, '-?[0-9]+\.?[0-9]*') AS n
SELECT '$type' AS type,
       toDate('$(ookla_quarter_start "$year" "$q")') AS quarter_start,
       quadkey, tile,
       round((toFloat64(n[1]) + toFloat64(n[3])) / 2, 4) AS tile_x,
       round((toFloat64(n[2]) + toFloat64(n[6])) / 2, 4) AS tile_y,
       toUInt32(avg_d_kbps) AS avg_d_kbps,
       toUInt32(avg_u_kbps) AS avg_u_kbps,
       toUInt32(avg_lat_ms) AS avg_lat_ms,
       $lat_down AS avg_lat_down_ms,
       $lat_up AS avg_lat_up_ms,
       toUInt32(tests) AS tests,
       toUInt32(devices) AS devices
FROM s3('$url', NOSIGN, 'Parquet',
        'quadkey String, tile String, avg_d_kbps Int64, avg_u_kbps Int64, avg_lat_ms Int64,
         avg_lat_down_ms Int32, avg_lat_up_ms Int32, tests Int64, devices Int64')
SQL
}

# ookla_load_unit <type> <year> <quarter>
ookla_load_unit() {
    local type="$1" year="$2" q="$3"
    local qs; qs="$(ookla_quarter_start "$year" "$q")"
    local key; key="$(ookla_key "$type" "$year" "$q")"
    local qid="ookla-$type-$year-q$q-$$"
    local sel; sel="$(ookla_select "$type" "$year" "$q")"
    log "$type $year Q$q: loading"
    if ! INSERT_QUERY_ID="$qid" ch_insert_local ookla_performance "$sel" \
            --input_format_parquet_allow_missing_columns 1 \
            >/dev/null 2>"$WORK_DIR/$type-$year-$q.err"; then
        warn "$type $year Q$q: insert failed: $(tail -2 "$WORK_DIR/$type-$year-$q.err" | tr '\n' ' ')"
        drop_parts_of ookla_performance "$qid"
        return 1
    fi
    local n; n="$(inserted_rows "$qid")"
    ch_query "INSERT INTO \`$DB\`.ookla_files (type, quarter_start, key, rows_loaded) VALUES ('$type', '$qs', '$key', $n)" >/dev/null
    log "$type $year Q$q: $(printf "%'d" "$n") rows"
}
