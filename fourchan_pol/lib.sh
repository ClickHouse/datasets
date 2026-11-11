# Raiders of the Lost Kek: 3.5 years of 4chan /pol/, scored for toxicity and tagged for entities.
#
# Papasavva, Zannettou, De Cristofaro, Stringhini and Blackburn, ICWSM 2020.
# Zenodo record 3606810, DOI 10.5281/zenodo.3606810, **CC BY 4.0**.
#
# One file: `pol_0616-1119_labeled.tar.zst`, 22.4 GiB, holding a tar of a single member -
# `pol_062016-112019_labeled.ndjson`, 113,863,367,433 bytes. One JSON object per line, and the
# object is a whole thread: `{"posts": [ ... ]}`. 3.3 million lines, 134.5 million posts.
#
# ## Static
#
# The corpus ends in November 2019 and was published in January 2020. There is no update
# script and nothing to refresh: it is a historical record, and the only reason this loader is
# resumable is that reading 113.9 GB of JSON takes a couple of hours and should not have to
# start again.
#
# ## Zenodo is slow and that is fine
#
# 5 MB/s on a single stream, and four parallel range requests measured 1.1 MB/s each - Zenodo
# caps the client, not the connection, so parallelism buys nothing and is merely rude. 22.4 GiB
# at 5 MB/s is about eighty minutes, once. The download is resumable and the MD5 Zenodo
# publishes is checked before a byte is parsed.
#
# ## The archive is never unpacked
#
# `zstd -dc | tar -xOf -` streams the single member to stdout, and `dd` cuts line-aligned
# chunks out of that stream; each chunk is read three times - posts, threads, entities - and
# deleted before the next is cut. Peak disk is the archive plus one chunk, not 114 GB.

KEK_RECORD="${KEK_RECORD:-3606810}"
KEK_FILE="${KEK_FILE:-pol_0616-1119_labeled.tar.zst}"
KEK_URL="${KEK_URL:-https://zenodo.org/api/records/$KEK_RECORD/files/$KEK_FILE/content}"
KEK_BYTES="${KEK_BYTES:-24039475594}"
KEK_MD5="${KEK_MD5:-3ad65640bf590d77af0f931045aef2e0}"
KEK_UA="${KEK_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"
KEK_CHUNK="${KEK_CHUNK:-8G}"

KEK_TABLES=(posts threads entities)
kek_table_of() { printf 'fourchan_pol_%s\n' "$1"; }

# kek_fetch -> the local path of the archive
#
# Checked against the size and the MD5 in the Zenodo record rather than against whatever the
# server sends back, because the thing being guarded against is a truncated or interrupted
# download that looks complete. The MD5 of 22 GiB takes about a minute and is worth it once.
kek_fetch() {
    local path="$WORK_DIR/$KEK_FILE" got try=0
    if [ -f "$path" ] && [ "$(stat -c %s "$path")" = "$KEK_BYTES" ] \
       && [ "$(state_get md5)" = "$KEK_MD5" ]; then
        log "$KEK_FILE: already downloaded and verified"
        printf '%s\n' "$path"; return 0
    fi
    while [ "$(stat -c %s "$path" 2>/dev/null || echo 0)" != "$KEK_BYTES" ]; do
        try=$((try + 1))
        [ "$try" -le 40 ] || die "$KEK_FILE: still short after 40 attempts"
        if [ "$try" -eq 1 ]; then
            log "fetching $KEK_FILE from Zenodo ($(numfmt --to=iec "$KEK_BYTES")), about 80 minutes"
        else
            log "  resuming at $(numfmt --to=iec "$(stat -c %s "$path" 2>/dev/null || echo 0)") (attempt $try)"
        fi
        curl -fsSL --http1.1 --max-time 21600 --retry 5 --retry-delay 60 --retry-all-errors \
             --speed-limit 200000 --speed-time 300 -C - -A "$KEK_UA" -o "$path" "$KEK_URL" || true
        sleep 10
    done
    log "verifying the MD5 Zenodo publishes"
    got="$(md5sum "$path" | cut -d' ' -f1)"
    [ "$got" = "$KEK_MD5" ] || die "$KEK_FILE: md5 is $got, the record says $KEK_MD5"
    state_set md5 "$KEK_MD5"
    printf '%s\n' "$path"
}

# kek_query <which> <chunk file>
kek_query() {
    printf '%s\n' "$(cat "$DATASET_DIR/extract/$1.sql")" | sed "s|__FILE__|$2|g"
}

# kek_load_chunk <chunk file> <chunk number>
kek_load_chunk() {
    local file="$1" n="$2" which table qid t0 t1 size counts=()
    local CH_INSERT_ARGS=(--min_insert_block_size_rows 20000000
                          --min_insert_block_size_bytes 2000000000)
    size="$(stat -c %s "$file")"
    t0="$(date +%s)"
    for which in "${KEK_TABLES[@]}"; do
        table="$(kek_table_of "$which")_staging"
        qid="kek-$n-$which-$$"
        INSERT_QUERY_ID="$qid" ch_insert_local "$table" "$(kek_query "$which" "$file")" \
            --max_threads "${KEK_THREADS:-16}" --max_memory_usage 30000000000 \
            || { drop_parts_of "$table" "$qid"; die "chunk $n: $which failed"; }
        counts+=("$(inserted_rows "$qid")")
    done
    t1="$(date +%s)"
    ch_query "INSERT INTO \`$DB\`.fourchan_pol_chunks (chunk, bytes, threads, posts, entities)
              VALUES ($n, $size, ${counts[1]}, ${counts[0]}, ${counts[2]})"
    log "chunk $n: $(numfmt --to=iec "$size") in $((t1 - t0))s - ${counts[1]} threads, ${counts[0]} posts, ${counts[2]} entities"
}

# kek_chunks <archive path> <first chunk to load>
#
# `tar -xOf -` writes exactly the member's bytes to stdout: no 512-byte header to skip and no
# NUL padding at the end to mistake for a JSON line. `dd iflag=fullblock` then takes exactly
# the requested bytes and reads no further - `head -c` may buffer past its limit on a pipe and
# the overshoot is unrecoverable - and the single `read` that follows completes whatever line
# the cut landed in the middle of.
kek_chunks() {
    local path="$1" from="$2" n=0 chunk="$WORK_DIR/chunk.json" blocks rest
    blocks="$(numfmt --from=iec "$KEK_CHUNK")"; blocks=$((blocks / 1048576))
    exec 3< <(zstd -dcq "$path" | tar -xOf -)
    while :; do
        n=$((n + 1))
        dd bs=1M count="$blocks" iflag=fullblock status=none <&3 > "$chunk" || true
        [ -s "$chunk" ] || break
        if IFS= read -r rest <&3; then printf '%s\n' "$rest" >> "$chunk"; fi
        if [ "$n" -le "$from" ]; then
            log "chunk $n: already loaded"
        else
            kek_load_chunk "$chunk" "$n"
            state_set chunk "$n"
        fi
    done
    exec 3<&-
    rm -f "$chunk"
    [ "$n" -gt 1 ] || die "the archive produced no chunks"
    log "$((n - 1)) chunks read"
}

# kek_run - the whole load.
kek_run() {
    local path which table staged rows done_chunks

    if [ "${KEK_FORCE:-0}" != 1 ] && [ "$(table_rows fourchan_pol_posts)" -gt 100000000 ]; then
        log "fourchan_pol is already loaded; nothing to do"
        return 0
    fi
    path="$(kek_fetch)"

    for which in "${KEK_TABLES[@]}"; do
        table="$(kek_table_of "$which")"
        table_exists "${table}_staging" || create_staging "$table" >/dev/null
    done
    # Merges are left running on the staging tables: fifteen chunks is fifteen parts a table,
    # and letting the background merges fold them together while the next chunk is parsed
    # costs nothing, because the load is CPU-bound on JSON.

    done_chunks="$(state_get chunk 0)"
    log "reading the archive from chunk $((done_chunks + 1)), $KEK_CHUNK at a time"
    kek_chunks "$path" "$done_chunks"

    for which in "${KEK_TABLES[@]}"; do
        table="$(kek_table_of "$which")"; staged="${table}_staging"
        rows="$(ch_query "SELECT count() FROM \`$DB\`.\`$staged\`")"
        [ "${rows:-0}" -gt 0 ] || die "$table: the staging table is empty"
        replace_from_staging "$table" "$staged" move
        log "$table: $(printf "%'d" "$rows") rows"
    done

    # 22 GiB of archive for a dataset that will never change again.
    rm -f "$path"
    state_set chunk 0
    log "done"
}
