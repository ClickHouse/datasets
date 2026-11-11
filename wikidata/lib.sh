# Wikidata: all 124 million entities, from the JSON dump of the whole wikibase.
#
# https://dumps.wikimedia.org/wikidatawiki/entities/ - `latest-all.json.bz2`, 96.6 GiB of bzip2
# holding **1.75 TB** of JSON, one entity per line between a `[` and a `]`. Remade every two or
# three days. CC0, which Wikimedia states explicitly for the namespaces this dump contains.
#
# 18x, not the 9.6x a sample of the first few hundred megabytes suggests: the head of the dump
# is the low-numbered items, which are large and various, and the bulk is scholarly-article
# items whose structure repeats almost exactly. Measured over the whole file by counting chunks.
#
# **Downloads come from the mirror, and that is not a convenience.** dumps.wikimedia.org serves
# this host at 5 MB/s and answers a second concurrent request with 429 Too Many Requests, so the
# dump alone would be a six-hour single-stream download every week. The mirror at
# dumps.wikimedia.your.org - one of the mirrors Wikimedia lists - serves the same bytes at
# 190-250 MB/s, which is nine minutes, and does not put the load on Wikimedia. The sizes are
# verified against the origin's own listing before anything is downloaded, so a mirror that has
# fallen behind or truncated a file cannot be mistaken for a good one.
#
# ## How it is loaded
#
# 1.75 TB does not fit on this disk beside anything else, so nothing is ever decompressed whole.
# `lbzip2 -dc` streams the dump at about 900 MB/s on this machine's 32 cores and dd cuts it
# into line-aligned chunks; each chunk is written, read six times by clickhouse-local - once per
# table - and deleted before the next is cut. Peak disk is one chunk.
#
# Six passes over the same bytes is the deliberate choice. One pass that produced six outputs
# would need the JSON held in an intermediate, and the intermediate is the same size as the
# input; re-reading a chunk that is still in page cache costs only the JSON parse, and the parse
# is what ClickHouse is good at. Measured end to end: 216 chunks of 8 GB in just under two
# hours, which is about 250 MB/s of JSON through all six passes.
#
# The chunks are numbered and the ledger records the last one loaded, so a run that dies resumes
# from where it stopped rather than from the beginning.

WIKIDATA_MIRROR="${WIKIDATA_MIRROR:-https://dumps.wikimedia.your.org}"
WIKIDATA_ORIGIN="${WIKIDATA_ORIGIN:-https://dumps.wikimedia.org}"
WIKIDATA_UA="${WIKIDATA_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"
# Bytes of JSON per chunk. 8 GB is 216 chunks of the current dump: small enough that a failed
# chunk is 80 seconds of rework, large enough that the per-chunk overhead disappears.
WIKIDATA_CHUNK="${WIKIDATA_CHUNK:-8G}"

# The six tables, and the extract query that fills each. Order matters only for the ledger.
WIKIDATA_TABLES=(entities terms sitelinks claims qualifiers references)

wikidata_table_of() { printf 'wikidata_%s\n' "$1"; }

# wikidata_dump_name -> the dated dump file name, e.g. wikidata-20261106-all.json.bz2
#
# `latest-all.json.bz2` is a copy of the newest dated file, and copying is not atomic: the name
# is the same while the bytes change. The dated directories are what the ledger records and what
# a resumed run must find unchanged, so the dated name is resolved first and used throughout.
wikidata_dump_name() {
    local html date
    html="$(curl -fsS --max-time 180 -A "$WIKIDATA_UA" "$WIKIDATA_ORIGIN/wikidatawiki/entities/")" \
        || die "could not list $WIKIDATA_ORIGIN/wikidatawiki/entities/"
    # The dated directories hold only the lexeme files; the all-entity dump lives beside them
    # under `latest-`, so the date comes from the directory listing and the name is built.
    date="$(grep -oE '^ *<a href="20[0-9]{6}/"' <<<"$html" | grep -oE '20[0-9]{6}' | sort | tail -n1)"
    [ -n "$date" ] || die "no dated dump directory on $WIKIDATA_ORIGIN/wikidatawiki/entities/"
    printf 'wikidata-%s-all.json.bz2\n' "$date"
}

# wikidata_dump_url <name> -> the mirror URL for that dump
#
# The dated file is published under the dated directory on the origin only for some products;
# the all-entity JSON is only ever `latest-all.json.bz2`. Both are tried, newest first, so the
# loader keeps working whichever layout a mirror has.
wikidata_dump_url() {
    local name="$1" date="${1//[^0-9]/}" u
    for u in "$WIKIDATA_MIRROR/wikidatawiki/entities/$date/$name" \
             "$WIKIDATA_MIRROR/wikidatawiki/entities/latest-all.json.bz2"; do
        if curl -fsSI --max-time 120 -A "$WIKIDATA_UA" "$u" >/dev/null 2>&1; then
            printf '%s\n' "$u"; return 0
        fi
    done
    die "neither the dated nor the latest dump is on $WIKIDATA_MIRROR"
}

# wikidata_size <url> -> Content-Length, or nothing
wikidata_size() {
    curl -fsSI --max-time 120 -A "$WIKIDATA_UA" "$1" | tr -d '\r' \
        | sed -nE 's/^[Cc]ontent-[Ll]ength: *([0-9]+)$/\1/p' | tail -n1
}

# wikidata_fetch <name> -> the local path of the dump
#
# Resumable, and checked against the origin's own Content-Length rather than the mirror's: a
# mirror serving a half-copied file reports the short length for both the HEAD and the GET, so
# comparing the mirror with itself proves nothing.
wikidata_fetch() {
    local name="$1" path="$WORK_DIR/$name" url want got
    url="$(wikidata_dump_url "$name")"
    want="$(wikidata_size "$WIKIDATA_ORIGIN/wikidatawiki/entities/latest-all.json.bz2")"
    [ -n "$want" ] || die "the origin did not say how big the dump is"
    if [ -f "$path" ] && [ "$(stat -c %s "$path")" = "$want" ]; then
        log "$name: already downloaded, $(numfmt --to=iec "$want")"
        printf '%s\n' "$path"; return 0
    fi
    got="$(wikidata_size "$url")"
    [ "$got" = "$want" ] \
        || die "$url is $got bytes, the origin says $want - the mirror is behind or truncated"
    log "fetching $name from $url ($(numfmt --to=iec "$want"))"
    # A hundred gigabytes over one connection does not arrive in one piece. The mirror dropped
    # this at 68.7 GB with `HTTP/2 stream 1 was not closed cleanly: PROTOCOL_ERROR`, which curl
    # reports as exit 92 and does not retry - `--retry` covers transport errors, not a stream
    # the peer half-closed. So: HTTP/1.1, which has no streams to break, and an explicit loop
    # that resumes with `-C -` until the file is the length the origin says it is. The loop is
    # the part that matters; any single curl invocation here is expected to fail eventually.
    local try=0
    while [ "$(stat -c %s "$path" 2>/dev/null || echo 0)" != "$want" ]; do
        try=$((try + 1))
        [ "$try" -le 20 ] || die "$name: still short after 20 attempts"
        [ "$try" -eq 1 ] || log "$name: resuming at $(numfmt --to=iec "$(stat -c %s "$path")") (attempt $try)"
        curl -fsS --http1.1 --max-time 14400 --retry 5 --retry-delay 30 --retry-all-errors \
             --speed-limit 1000000 --speed-time 120 -C - -A "$WIKIDATA_UA" -o "$path" "$url" \
            || true
        sleep 5
    done
    printf '%s\n' "$path"
}

# wikidata_query <which> <chunk file> -> the extract query with the placeholders filled in
#
# extract/value.sql is the twelve-column value projection, shared by the three snak queries so
# that `value`, `amount`, `time_precision` and the rest mean the same thing in all of them. It
# is substituted here rather than copied into each file, because three copies of eighteen lines
# of JSON extraction is three places for them to drift apart.
wikidata_query() {
    local which="$1" file="$2" q
    q="$(cat "$DATASET_DIR/extract/$which.sql")"
    if [[ "$q" == *__VALUE__* ]]; then
        local value; value="$(grep -v '^--' "$DATASET_DIR/extract/value.sql")"
        q="${q//__VALUE__/$value}"
    fi
    printf '%s\n' "${q//__FILE__/$file}"
}

# wikidata_load_chunk <chunk file> <chunk number>
# Reads one chunk six times, once per table, and appends each result to the staging tables.
#
# max_threads is held down because this runs beside every other loader on the machine; the JSON
# parse would otherwise take all 32 cores and starve them. max_memory_usage bounds the ARRAY JOIN
# that explodes an entity's statements, which is the only part that can grow with one input row.
wikidata_load_chunk() {
    local file="$1" n="$2" which table qid t0 t1 size
    # One part per table per chunk rather than one per million rows: fewer parts for the
    # background merges to work through, and fewer objects in the bucket while it happens.
    local CH_INSERT_ARGS=(--min_insert_block_size_rows 20000000
                          --min_insert_block_size_bytes 2000000000)
    size="$(stat -c %s "$file")"
    # The last chunk ends with the dump's closing `]`, which is not an entity.
    if [ "$(tail -c 2 "$file")" = "]" ]; then truncate -s "$((size - 2))" "$file"; fi
    t0="$(date +%s)"
    for which in "${WIKIDATA_TABLES[@]}"; do
        table="$(wikidata_table_of "$which")_staging"
        qid="wikidata-$n-$which-$$"
        INSERT_QUERY_ID="$qid" ch_insert_local "$table" "$(wikidata_query "$which" "$file")" \
            --max_threads 16 --max_memory_usage 30000000000 \
            || { drop_parts_of "$table" "$qid"; die "chunk $n: $which failed"; }
    done
    t1="$(date +%s)"
    log "chunk $n: $(numfmt --to=iec "$size") of JSON in $((t1 - t0))s"
}

# wikidata_chunks <dump path> <first chunk to load>
#
# Cuts the decompressed stream into line-aligned chunks without ever holding more than one on
# disk. `dd iflag=fullblock` takes exactly the requested bytes and reads no further - `head -c`
# is not safe here, because it may buffer past its limit on a pipe and the overshoot is gone -
# and the single `read` that follows finishes whatever line the cut landed in the middle of.
wikidata_chunks() {
    local path="$1" from="$2" n=0 chunk="$WORK_DIR/chunk.json" blocks rest
    blocks="$(numfmt --from=iec "$WIKIDATA_CHUNK")"; blocks=$((blocks / 1048576))
    exec 3< <(lbzip2 -dc "$path")
    IFS= read -r _ <&3 || die "the dump is empty"      # the opening `[`
    while :; do
        n=$((n + 1))
        dd bs=1M count="$blocks" iflag=fullblock status=none <&3 > "$chunk" || true
        [ -s "$chunk" ] || break
        if IFS= read -r rest <&3; then printf '%s\n' "$rest" >> "$chunk"; fi
        if [ "$n" -le "$from" ]; then
            log "chunk $n: already loaded from this dump"
        else
            wikidata_load_chunk "$chunk" "$n"
            state_set chunk "$n"
        fi
    done
    exec 3<&-
    rm -f "$chunk"
    [ "$n" -gt 1 ] || die "the dump produced no chunks"
    log "$((n - 1)) chunks read"
}

# wikidata_run - the whole load.
wikidata_run() {
    local name path date done_chunks which table staged rows

    name="$(wikidata_dump_name)"
    date="${name//[^0-9]/}"
    if [ "${WIKIDATA_FORCE:-0}" != 1 ] \
       && [ "$(ch_query "SELECT count() FROM \`$DB\`.wikidata_dumps FINAL WHERE dump = '$name'")" \
            -ge "${#WIKIDATA_TABLES[@]}" ]; then
        log "$name is already loaded; nothing to do"
        return 0
    fi
    log "loading $name"

    path="$(wikidata_fetch "$name")"

    # A resumed run keeps the staging tables and the chunks already in them; a new dump starts
    # clean, because yesterday's half-loaded staging is not a prefix of today's.
    if [ "$(state_get dump)" != "$name" ]; then
        log "new dump: clearing any staging from $(state_get dump '(none)')"
        for which in "${WIKIDATA_TABLES[@]}"; do
            ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$(wikidata_table_of "$which")_staging\`"
        done
        state_set dump "$name"
        state_set chunk 0
    fi
    for which in "${WIKIDATA_TABLES[@]}"; do
        table="$(wikidata_table_of "$which")"
        table_exists "${table}_staging" || create_staging "$table" >/dev/null
    done
    # Merges are deliberately left running on the staging tables. A hundred and twenty-five
    # chunks is a hundred and twenty-five parts a table, and consolidating them at the end -
    # which is what compact_staging would otherwise have to do in one OPTIMIZE FINAL over 1.5
    # billion rows on object storage - is hours. Letting the background merges do it while the
    # next chunk is being parsed costs nothing, because the load is CPU-bound on JSON.

    done_chunks="$(state_get chunk 0)"
    log "streaming the dump from chunk $((done_chunks + 1)), $WIKIDATA_CHUNK at a time"
    wikidata_chunks "$path" "$done_chunks"

    log "all chunks in; swapping $((${#WIKIDATA_TABLES[@]})) tables"
    for which in "${WIKIDATA_TABLES[@]}"; do
        table="$(wikidata_table_of "$which")"
        staged="${table}_staging"
        rows="$(ch_query "SELECT count() FROM \`$DB\`.\`$staged\`")"
        [ "${rows:-0}" -gt 0 ] || die "$table: the staging table is empty"
        replace_from_staging "$table" "$staged" move
        ch_query "INSERT INTO \`$DB\`.wikidata_dumps (dump, generated, table, rows)
                  VALUES ('$name', '${date:0:4}-${date:4:2}-${date:6:2}', '$table', $rows)"
        log "$table: $(printf "%'d" "$rows") rows"
    done

    find "$WORK_DIR" -maxdepth 1 -name 'wikidata-*-all.json.bz2' ! -name "$name" -delete
    state_set chunk 0
    log "done: $name"
}
