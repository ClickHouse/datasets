# Wikimedia Commons: the metadata of 150 million files, and the structured data about them.
#
# Two sources on two cadences:
#
#   https://dumps.wikimedia.org/commonswiki/<date>/   the MediaWiki tables, monthly - image,
#       page, categorylinks, linktarget, geo_tags, globalimagelinks. 72 GB of gzip holding
#       about 360 GB of `INSERT INTO ... VALUES` which ClickHouse reads natively with its
#       MySQLDump format, straight out of the .gz, at around 600 MB/s. No decompression step.
#
#   https://dumps.wikimedia.org/commonswiki/entities/ the Structured Data on Commons wikibase,
#       weekly - `latest-mediainfo.json.bz2`, 57.9 GiB holding 490 GB of JSON. Chunked the same
#       way wikidata is, because it is the same shape of data and the same size of problem.
#
# **Downloads come from dumps.wikimedia.your.org**, one of the mirrors Wikimedia lists.
# dumps.wikimedia.org serves this host at 5 MB/s and answers a second concurrent request with
# 429; the mirror serves the same bytes at 140-250 MB/s. Sizes are verified against the origin
# before use, so a mirror that has fallen behind cannot be mistaken for a good one.
#
# **The dump to use is the newest one in which every table is `done`.** A commonswiki run takes
# days and the `latest/` directory is per-file, so it will happily mix a finished `image` from
# one month with a finished `page` from another, and `20261101/` had `image` in-progress and
# `categorylinks` not started while this was written. dumpstatus.json is the only thing that
# knows, so the loader reads it and walks backwards until it finds a complete set.

COMMONS_MIRROR="${COMMONS_MIRROR:-https://dumps.wikimedia.your.org}"
COMMONS_ORIGIN="${COMMONS_ORIGIN:-https://dumps.wikimedia.org}"
COMMONS_UA="${COMMONS_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"
COMMONS_CHUNK="${COMMONS_CHUNK:-8G}"
# Threads per extract. The machine runs every other loader in this collection at the same
# time, so this is deliberately short of the core count; raise it only on an idle box.
COMMONS_THREADS="${COMMONS_THREADS:-16}"

# <table>:<dump job>:<dump table>[,<second dump table>]
# The MediaWiki tables, in load order. page first: it is the hub every other table joins to,
# and a run that stops after it has left something usable.
COMMONS_SQL=(
    "commons_pages:pagetable:page"
    "commons_files:imagetable:image,page"
    "commons_geotags:geotagstable:geo_tags"
    "commons_usage:globalimagelinkstable:globalimagelinks"
    "commons_categories:categorylinkstable:categorylinks,linktarget"
)
COMMONS_SQL_JOBS=(pagetable imagetable geotagstable globalimagelinkstable categorylinkstable linktargettable)
# The two tables that come out of the mediainfo JSON.
COMMONS_ENTITY_TABLES=(captions statements)

# Which extract query fills which table.
commons_query_of() {
    case "$1" in
        commons_pages) echo pages ;; commons_files) echo files ;;
        commons_geotags) echo geotags ;; commons_usage) echo usage ;;
        commons_categories) echo categories ;;
        *) die "no extract query for $1" ;;
    esac
}

# commons_size <url>
commons_size() {
    curl -fsSI --max-time 120 -A "$COMMONS_UA" "$1" | tr -d '\r' \
        | sed -nE 's/^[Cc]ontent-[Ll]ength: *([0-9]+)$/\1/p' | tail -n1
}

# commons_fetch <url> <path> <expected bytes>
#
# A hundred gigabytes over one connection does not arrive in one piece: the mirror drops a long
# transfer with `HTTP/2 stream was not closed cleanly`, which curl reports as exit 92 and does
# not retry. HTTP/1.1 has no streams to break, and the loop resumes with `-C -` until the file
# is the length the origin says it is.
commons_fetch() {
    local url="$1" path="$2" want="$3" try=0
    if [ -f "$path" ] && [ "$(stat -c %s "$path")" = "$want" ]; then
        log "$(basename "$path"): already downloaded, $(numfmt --to=iec "$want")"
        return 0
    fi
    log "fetching $(basename "$path") ($(numfmt --to=iec "$want"))"
    while [ "$(stat -c %s "$path" 2>/dev/null || echo 0)" != "$want" ]; do
        try=$((try + 1))
        [ "$try" -le 20 ] || die "$(basename "$path"): still short after 20 attempts"
        [ "$try" -eq 1 ] || log "  resuming at $(numfmt --to=iec "$(stat -c %s "$path")") (attempt $try)"
        curl -fsS --http1.1 --max-time 14400 --retry 5 --retry-delay 30 --retry-all-errors \
             --speed-limit 1000000 --speed-time 120 -C - -A "$COMMONS_UA" -o "$path" "$url" || true
        sleep 5
    done
}

# commons_sql_dump -> the newest dated commonswiki dump in which every table we need is done
commons_sql_dump() {
    local html dates d status
    html="$(curl -fsS --max-time 180 -A "$COMMONS_UA" "$COMMONS_ORIGIN/commonswiki/")" \
        || die "could not list $COMMONS_ORIGIN/commonswiki/"
    dates="$(grep -oE '"20[0-9]{6}/"' <<<"$html" | grep -oE '20[0-9]{6}' | sort -r)"
    for d in $dates; do
        status="$(curl -fsS --max-time 180 -A "$COMMONS_UA" \
                  "$COMMONS_ORIGIN/commonswiki/$d/dumpstatus.json" 2>/dev/null \
                  | python3 -c "
import json, sys
need = '$(IFS=,; echo "${COMMONS_SQL_JOBS[*]}")'.split(',')
try: jobs = json.load(sys.stdin)['jobs']
except Exception: print('no'); raise SystemExit
print('yes' if all((jobs.get(j) or {}).get('status') == 'done' for j in need) else 'no')
" 2>/dev/null)"
        if [ "$status" = yes ]; then printf '%s\n' "$d"; return 0; fi
        log "commonswiki $d is not complete; looking further back"
    done
    die "no commonswiki dump has every table we need"
}

# commons_mediainfo_date -> the date of the mediainfo dump that `latest-` currently is
#
# The mirror carries only `latest-mediainfo.json.bz2`, and `latest-` is a name, not a date. The
# dated copy lives in a dated directory and - this caught me - the directory's date and the
# file's date disagree: `entities/20261102/` holds `commons-20261105-mediainfo.json.bz2`. So the
# date is resolved by matching lengths: walk the dated directories newest first and take the one
# whose file is exactly as long as `latest-`. The date recorded in the ledger is then provably
# the date of the bytes that were downloaded.
commons_mediainfo_date() {
    local want dirs d name got
    want="$(commons_size "$COMMONS_ORIGIN/commonswiki/entities/latest-mediainfo.json.bz2")"
    [ -n "$want" ] || die "the origin did not say how big latest-mediainfo.json.bz2 is"
    dirs="$(curl -fsS --max-time 180 -A "$COMMONS_UA" "$COMMONS_ORIGIN/commonswiki/entities/" \
            | grep -oE '"20[0-9]{6}/"' | grep -oE '20[0-9]{6}' | sort -r)"
    for d in $dirs; do
        name="$(curl -fsS --max-time 180 -A "$COMMONS_UA" "$COMMONS_ORIGIN/commonswiki/entities/$d/" \
                | grep -oE 'commons-20[0-9]{6}-mediainfo\.json\.bz2' | head -n1)"
        [ -n "$name" ] || continue
        got="$(commons_size "$COMMONS_ORIGIN/commonswiki/entities/$d/$name")"
        if [ "$got" = "$want" ]; then grep -oE '20[0-9]{6}' <<<"$name"; return 0; fi
    done
    die "no dated mediainfo dump has the same length as latest-mediainfo.json.bz2"
}

# commons_loaded <source> <dump> <table>
commons_loaded() {
    local rows
    rows="$(ch_query "SELECT rows FROM \`$DB\`.commons_dumps FINAL
                      WHERE source = '$1' AND dump = '$2' AND table = '$3'")"
    [ -n "$rows" ] && [ "$rows" = "$(table_rows "$3")" ]
}

commons_record() {
    local source="$1" dump="$2" table="$3" rows="$4" d="${2//[^0-9]/}"
    ch_query "INSERT INTO \`$DB\`.commons_dumps (source, dump, generated, table, rows)
              VALUES ('$source', '$dump', '${d:0:4}-${d:4:2}-${d:6:2}', '$table', $rows)"
}

# commons_load_sql <date>
# One clickhouse-local per table, reading the gzipped mysqldump in place and streaming the
# result into a staging table. The two that join - files to page, categorylinks to linktarget -
# need room for the right-hand side as a hash table; 150 million short page rows is a few
# gigabytes and the category names rather less.
commons_load_sql() {
    local date="$1" spec table job files f path staged rows query mem
    # One part per twenty million rows rather than per million. categorylinks is 1.2 billion
    # rows in a single insert, and at the default block size that is a thousand parts for the
    # background merges to work through and a thousand parts' worth of objects in the bucket.
    local CH_INSERT_ARGS=(--min_insert_block_size_rows 20000000
                          --min_insert_block_size_bytes 2000000000)
    for spec in "${COMMONS_SQL[@]}"; do
        IFS=: read -r table job files <<<"$spec"
        if [ "${COMMONS_FORCE:-0}" != 1 ] && commons_loaded commonswiki "$date" "$table"; then
            log "$table: already loaded from commonswiki $date"
            continue
        fi
        local paths=()
        for f in ${files//,/ }; do
            path="$WORK_DIR/commonswiki-$date-$f.sql.gz"
            commons_fetch "$COMMONS_MIRROR/commonswiki/$date/$(basename "$path")" "$path" \
                "$(commons_size "$COMMONS_ORIGIN/commonswiki/$date/$(basename "$path")")"
            paths+=("$path")
        done
        query="$(cat "$DATASET_DIR/extract/$(commons_query_of "$table").sql")"
        query="${query//__FILE__/${paths[0]}}"
        [ "${#paths[@]}" -lt 2 ] || query="${query//__FILE2__/${paths[1]}}"
        mem=20000000000
        case "$table" in commons_files|commons_categories) mem=70000000000 ;; esac

        staged="$(create_staging "$table")"
        log "$table: reading $(basename "${paths[0]}")"
        INSERT_QUERY_ID="commons-$table-$$" ch_insert_local "$staged" "$query" \
            --max_threads "$COMMONS_THREADS" --max_memory_usage "$mem" \
            --join_algorithm parallel_hash --max_bytes_before_external_group_by 0 \
            || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$staged\`"; die "$table: the load failed"; }
        rows="$(ch_query "SELECT count() FROM \`$DB\`.\`$staged\`")"
        [ "${rows:-0}" -gt 0 ] || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$staged\`"
                                   die "$table: nothing was read"; }
        replace_from_staging "$table" "$staged" move
        commons_record commonswiki "$date" "$table" "$rows"
        log "$table: $(printf "%'d" "$rows") rows"
    done
}

# commons_load_entity_chunk <chunk file> <chunk number>
commons_load_entity_chunk() {
    local file="$1" n="$2" which table qid t0 t1 size query
    local CH_INSERT_ARGS=(--min_insert_block_size_rows 20000000
                          --min_insert_block_size_bytes 2000000000)
    size="$(stat -c %s "$file")"
    if [ "$(tail -c 2 "$file")" = "]" ]; then truncate -s "$((size - 2))" "$file"; fi
    t0="$(date +%s)"
    for which in "${COMMONS_ENTITY_TABLES[@]}"; do
        table="commons_${which}_staging"
        qid="commons-$n-$which-$$"
        query="$(cat "$DATASET_DIR/extract/$which.sql")"
        if [[ "$query" == *__VALUE__* ]]; then
            query="${query//__VALUE__/$(grep -v '^--' "$DATASET_DIR/extract/value.sql")}"
        fi
        INSERT_QUERY_ID="$qid" ch_insert_local "$table" "${query//__FILE__/$file}" \
            --max_threads "$COMMONS_THREADS" --max_memory_usage 30000000000 \
            || { drop_parts_of "$table" "$qid"; die "chunk $n: $which failed"; }
    done
    t1="$(date +%s)"
    log "chunk $n: $(numfmt --to=iec "$size") of JSON in $((t1 - t0))s"
}

# commons_load_entities <date>
# The structured data, chunked out of the bz2 the way wikidata is - see wikidata/lib.sh for why
# `dd iflag=fullblock` and not `head -c`.
commons_load_entities() {
    local date="$1" path n=0 chunk blocks rest from which table rows staged
    local all_in=1
    for which in "${COMMONS_ENTITY_TABLES[@]}"; do
        commons_loaded mediainfo "$date" "commons_$which" || all_in=0
    done
    if [ "${COMMONS_FORCE:-0}" != 1 ] && [ "$all_in" = 1 ]; then
        log "the structured data of mediainfo $date is already loaded"
        return 0
    fi

    path="$WORK_DIR/commons-$date-mediainfo.json.bz2"
    commons_fetch "$COMMONS_MIRROR/commonswiki/entities/latest-mediainfo.json.bz2" "$path" \
        "$(commons_size "$COMMONS_ORIGIN/commonswiki/entities/latest-mediainfo.json.bz2")"

    if [ "$(state_get mediainfo)" != "$date" ]; then
        for which in "${COMMONS_ENTITY_TABLES[@]}"; do
            ch_query "DROP TABLE IF EXISTS \`$DB\`.\`commons_${which}_staging\`"
        done
        state_set mediainfo "$date"
        state_set chunk 0
    fi
    for which in "${COMMONS_ENTITY_TABLES[@]}"; do
        table_exists "commons_${which}_staging" || create_staging "commons_$which" >/dev/null
    done

    from="$(state_get chunk 0)"
    chunk="$WORK_DIR/chunk.json"
    blocks="$(numfmt --from=iec "$COMMONS_CHUNK")"; blocks=$((blocks / 1048576))
    log "streaming the structured data from chunk $((from + 1)), $COMMONS_CHUNK at a time"
    exec 3< <(lbzip2 -dc "$path")
    IFS= read -r _ <&3 || die "the mediainfo dump is empty"
    while :; do
        n=$((n + 1))
        dd bs=1M count="$blocks" iflag=fullblock status=none <&3 > "$chunk" || true
        [ -s "$chunk" ] || break
        if IFS= read -r rest <&3; then printf '%s\n' "$rest" >> "$chunk"; fi
        if [ "$n" -le "$from" ]; then
            log "chunk $n: already loaded from this dump"
        else
            commons_load_entity_chunk "$chunk" "$n"
            state_set chunk "$n"
        fi
    done
    exec 3<&-
    rm -f "$chunk"

    for which in "${COMMONS_ENTITY_TABLES[@]}"; do
        table="commons_$which"; staged="${table}_staging"
        rows="$(ch_query "SELECT count() FROM \`$DB\`.\`$staged\`")"
        [ "${rows:-0}" -gt 0 ] || die "$table: the staging table is empty"
        replace_from_staging "$table" "$staged" move
        commons_record mediainfo "$date" "$table" "$rows"
        log "$table: $(printf "%'d" "$rows") rows"
    done
    state_set chunk 0
}

# commons_run - both halves.
commons_run() {
    local sql_date mi_date
    sql_date="$(commons_sql_dump)"
    log "the newest complete commonswiki dump is $sql_date"
    commons_load_sql "$sql_date"

    mi_date="$(commons_mediainfo_date)"
    [ -n "$mi_date" ] || die "no mediainfo dump found"
    log "the newest mediainfo dump is $mi_date"
    commons_load_entities "$mi_date"

    # Only on success, and everything: 134 GB of dumps that are superseded next month, against
    # a disk this collection is always short of. A run that failed leaves them, so the retry
    # does not download them again.
    find "$WORK_DIR" -maxdepth 1 \( -name 'commonswiki-*.sql.gz' \
                                   -o -name 'commons-*-mediainfo.json.bz2' \) -delete
    log "done: commonswiki $sql_date, mediainfo $mi_date"
}
