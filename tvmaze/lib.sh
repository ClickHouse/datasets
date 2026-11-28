# TVmaze: the TV database, crawled show by show through its public API.
#
# https://www.tvmaze.com/api - CC BY-SA 4.0, attribution by linking back to TVmaze.
#
# There is no bulk download. What there is, is an update index - /updates/shows lists every show
# in the database with the time it last changed, and TVmaze marks a show changed whenever anything
# under it changes (an episode, a cast credit, a season) - and per-show endpoints. So a run is:
#
#   1. fetch the index (one request, 3 MB, ~92,000 shows);
#   2. compare it with tvmaze_show_json FINAL, which holds each loaded show's `updated`: the
#      shows that are missing or older are pending, the shows no longer in the index are gone;
#   3. tombstone the gone ones, and fetch the pending ones - two requests each, see fetch.py - in
#      batches of TVMAZE_BATCH, inserting each batch as it completes;
#   4. rebuild every normalised table from tvmaze_show_json FINAL, through staging and a swap.
#
# The first run is the whole crawl: ~92,000 shows, ~184,000 requests, about 27 hours at the 2
# requests a second TVmaze guarantees. Every later run fetches only what changed, a few hundred
# shows on an ordinary day.
#
# Idempotency. tvmaze_show_json is a ReplacingMergeTree keyed on the show id, so inserting a batch
# twice - a run killed between its insert and anything after it - leaves one row per show under
# FINAL, and the next run's comparison finds those shows already loaded. There is no separate
# ledger to fall out of step with: the table is the ledger. The normalised tables are rebuilt whole
# each run, so they cannot accumulate duplicates either, and an episode TVmaze deletes disappears
# from them on the next rebuild.
#
#   TVMAZE_LIMIT=N        fetch only the first N pending shows (smoke tests; the run then does not
#                         complain that shows are still pending)
#   TVMAZE_BATCH=500      shows per fetch-and-insert batch: ~8 minutes of work at most to lose
#   TVMAZE_RPS=2          requests per second (fetch.py)
#   TVMAZE_MAX_PENDING    pending shows tolerated at the end of a full run (default 1000, ~1%)
#   TVMAZE_MIN_INDEX      fewest shows the index may list before the run refuses it (default 85000)
#   TVMAZE_SKIP_FETCH=1   only rebuild the normalised tables

TVMAZE_API="${TVMAZE_API:-https://api.tvmaze.com}"
TVMAZE_TABLES="tvmaze_shows tvmaze_episodes tvmaze_cast tvmaze_crew tvmaze_akas tvmaze_seasons tvmaze_people tvmaze_networks"

tvmaze_curl() {
    curl -fsS --retry 5 --retry-delay 10 --max-time 300 \
        -A "ClickHouse-datasets/1.0 (+https://github.com/ClickHouse/datasets)" "$@"
}

# tvmaze_index <out tsv> - "<id>\t<updated>" for every show TVmaze lists, sorted by id
tvmaze_index() {
    local out="$1" raw="$WORK_DIR/updates.json" n
    tvmaze_curl "$TVMAZE_API/updates/shows" -o "$raw" || die "could not fetch the update index"
    # One JSON object, {"<id>": <unix time>, ...}: read whole and taken apart in clickhouse-local.
    ch_local --query "
        SELECT toUInt32(kv.1) AS id, kv.2 AS updated
        FROM file('$raw', RawBLOB)
        ARRAY JOIN JSONExtractKeysAndValues(raw_blob, 'UInt32') AS kv
        ORDER BY id FORMAT TSV" > "$out" || die "could not parse the update index"
    n="$(wc -l < "$out")"
    # A short index is the source failing, not ninety thousand shows deleted overnight - and read
    # as the latter it would tombstone the collection.
    [ "$n" -ge "${TVMAZE_MIN_INDEX:-85000}" ] \
        || die "the update index lists only $n shows (expected at least ${TVMAZE_MIN_INDEX:-85000})"
    printf '%s\n' "$n"
}

# tvmaze_have <out tsv> - "<id>\t<updated>\t<deleted>" for every show in tvmaze_show_json, its
# newest row - tombstones included, which FINAL would hide. A show that answers 404 while the index
# still lists it gets a tombstone carrying the index's timestamp, and must count as up to date at
# that timestamp; otherwise it would be fetched again, and reported pending, on every run.
tvmaze_have() {
    ch_query "SELECT id, toUInt32(argMax(updated, fetched_at)), argMax(deleted, fetched_at)
              FROM \`$DB\`.tvmaze_show_json GROUP BY id ORDER BY id FORMAT TSV" > "$1" \
        || die "could not read tvmaze_show_json"
}

# tvmaze_diff <index tsv> <have tsv> <pending out> <gone out>
#   pending: "<id>\t<updated>" in the index, and missing from the table or older there than the
#            index says
#   gone:    live in the table, and no longer in the index
# Older and not different: a show fetched moments after it changed is newer in the table than in
# an index fetched before, and must not be fetched again for that.
tvmaze_diff() {
    local idx="$1" have="$2"
    ch_local --query "
        SELECT i.id, i.updated FROM file('$idx', TSV, 'id UInt32, updated UInt32') AS i
        LEFT JOIN file('$have', TSV, 'id UInt32, updated UInt32, deleted UInt8') AS h ON i.id = h.id
        WHERE h.id = 0 OR h.updated < i.updated ORDER BY i.id FORMAT TSV" > "$3" \
        || die "could not compute the pending shows"
    ch_local --query "
        SELECT id FROM file('$have', TSV, 'id UInt32, updated UInt32, deleted UInt8')
        WHERE deleted = 0 AND id NOT IN (SELECT id FROM file('$idx', TSV, 'id UInt32, updated UInt32'))
        ORDER BY id FORMAT TSV" > "$4" \
        || die "could not compute the deleted shows"
}

# tvmaze_tombstone <ids file> - hide these shows from tvmaze_show_json FINAL
tvmaze_tombstone() {
    local f="$1" rows="$WORK_DIR/tombstones.ndjson"
    [ -s "$f" ] || return 0
    awk -v now="$(date -u '+%F %T')" \
        '{ printf "{\"id\":%d,\"updated\":0,\"fetched_at\":\"%s\",\"deleted\":1,\"show\":\"\",\"episodes\":\"\"}\n", $1, now }' \
        "$f" > "$rows"
    ch --query "INSERT INTO \`$DB\`.tvmaze_show_json FORMAT JSONEachRow" < "$rows" \
        || die "could not insert the tombstones"
    rm -f "$rows"
}

# tvmaze_fetch <pending file: id<TAB>index updated> - sets TVMAZE_FETCHED and TVMAZE_FAILED. Not run in a subshell,
# so that its die stops the run rather than the subshell.
tvmaze_fetch() {
    local pending="$1" dir="$WORK_DIR/batches" chunk out rc n want fetched=0 failed=0 i=0 total
    rm -rf "$dir"; mkdir -p "$dir"
    total="$(wc -l < "$pending")"
    split -l "${TVMAZE_BATCH:-500}" -d -a 5 "$pending" "$dir/ids."
    for chunk in "$dir"/ids.*; do
        out="${chunk/ids./rows.}"
        want="$(wc -l < "$chunk")"
        rc=0
        python3 -I "$DATASET_DIR/fetch.py" "$chunk" "$out" || rc=$?
        [ -f "$out" ] || die "fetch.py exited $rc without writing $out"
        n="$(wc -l < "$out")"
        if [ "$n" -gt 0 ]; then
            ch --query "INSERT INTO \`$DB\`.tvmaze_show_json FORMAT JSONEachRow" < "$out" \
                || die "could not insert $(basename "$out")"
        fi
        fetched=$(( fetched + n )); failed=$(( failed + want - n )); i=$(( i + want ))
        rm -f "$chunk" "$out"
        case "$rc" in
            0) ;;
            3) warn "$(( want - n )) of $want shows in this batch could not be fetched; they stay pending" ;;
            75) die "TVmaze is refusing requests; stopped after $fetched shows (the ones fetched are loaded)" ;;
            *) die "fetch.py failed with exit code $rc" ;;
        esac
        log "fetched $i of $total pending shows ($failed failed)"
    done
    TVMAZE_FETCHED="$fetched"; TVMAZE_FAILED="$failed"
}

# tvmaze_check_columns <table> <select file> - the SELECT's output names are the table's columns,
# in order. INSERT ... SELECT matches by position, so a column added to one and not the other
# would shift every value after it into its neighbour without an error.
tvmaze_check_columns() {
    local t="$1" f="$2" want got
    want="$(ch_query "SELECT name FROM system.columns WHERE database = '$DB' AND table = '$t' ORDER BY position" | paste -sd,)"
    got="$(ch_query "DESCRIBE ($(grep -v '^ *--' "$f"))" --database "$DB" | cut -f1 | paste -sd,)"
    [ "$want" = "$got" ] || die "$f does not produce the columns of $t:
  table:  $want
  select: $got"
}

# tvmaze_rebuild <built_at> <index shows> <pending> <fetched> <deleted>
tvmaze_rebuild() {
    local built_at="$1" index_n="$2" pending_n="$3" fetched_n="$4" deleted_n="$5" t f s n loaded
    loaded="$(ch_query "SELECT count() FROM \`$DB\`.tvmaze_show_json FINAL")"
    [ "$loaded" -gt 0 ] || die "tvmaze_show_json is empty; nothing to rebuild from"
    for t in $TVMAZE_TABLES; do
        f="$DATASET_DIR/extract/$t.sql"
        tvmaze_check_columns "$t" "$f"
        s="$(create_staging "$t")"
        if ! ch --database "$DB" --query "INSERT INTO \`$DB\`.\`$s\` $(grep -v '^ *--' "$f")" < /dev/null; then
            ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"
            die "$t: the rebuild failed"
        fi
        n="$(table_rows "$s")"
        [ "$n" -gt 0 ] || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; die "$t: the rebuild produced no rows"; }
        replace_from_staging "$t" "$s"
        ch_query "INSERT INTO \`$DB\`.tvmaze_builds
                  (built_at, table, rows, index_shows, loaded_shows, pending_shows, fetched_shows, deleted_shows)
                  VALUES ('$built_at', '$t', $n, $index_n, $loaded, $pending_n, $fetched_n, $deleted_n)"
        log "$t: $(printf "%'d" "$n") rows"
    done
}

# tvmaze_run - index, compare, tombstone, fetch, rebuild.
tvmaze_run() {
    local built_at idx="$WORK_DIR/index.tsv" have="$WORK_DIR/have.tsv" pending="$WORK_DIR/pending.txt"
    local gone="$WORK_DIR/gone.txt" index_n have_n pending_n gone_n fetched=0 failed=0 left
    built_at="$(date -u '+%F %T')"
    index_n="$(tvmaze_index "$idx")"
    tvmaze_have "$have"
    tvmaze_diff "$idx" "$have" "$pending" "$gone"
    have_n="$(awk -F'\t' '$3 == 0' "$have" | wc -l)"; pending_n="$(wc -l < "$pending")"; gone_n="$(wc -l < "$gone")"
    log "the index lists $index_n shows; $have_n are loaded, $pending_n are new or changed, $gone_n are gone"

    if [ "${TVMAZE_SKIP_FETCH:-0}" != 1 ]; then
        # TVmaze deletes a handful of shows a week. Hundreds at once is the index being wrong.
        if [ "$gone_n" -gt $(( have_n / 50 + 100 )) ] && [ "${TVMAZE_ALLOW_MASS_DELETE:-0}" != 1 ]; then
            die "$gone_n loaded shows are missing from the index; refusing to delete them (TVMAZE_ALLOW_MASS_DELETE=1 overrides)"
        fi
        tvmaze_tombstone "$gone"
        if [ -n "${TVMAZE_LIMIT:-}" ]; then
            head -n "$TVMAZE_LIMIT" "$pending" > "$pending.limited" && mv "$pending.limited" "$pending"
            log "TVMAZE_LIMIT=$TVMAZE_LIMIT: fetching only $(wc -l < "$pending") shows"
        fi
        if [ -s "$pending" ]; then
            tvmaze_fetch "$pending"
            fetched="$TVMAZE_FETCHED"; failed="$TVMAZE_FAILED"
        fi
    fi

    # What is still out of date, measured again rather than inferred from the counters.
    tvmaze_have "$have"
    tvmaze_diff "$idx" "$have" "$pending" "$gone"
    left="$(wc -l < "$pending")"
    tvmaze_rebuild "$built_at" "$index_n" "$left" "$fetched" "$gone_n"
    log "done: $fetched shows fetched, $failed failed, $gone_n deleted, $left still pending"
    if [ -z "${TVMAZE_LIMIT:-}" ] && [ "$left" -gt "${TVMAZE_MAX_PENDING:-1000}" ]; then
        die "$left shows in the index are still not loaded; run again"
    fi
}
