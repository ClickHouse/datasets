# clickhouse_binary: every byte of every ClickHouse server binary ever packaged.
#
# A unit is one binary - one (version, arch) - and units are immutable: a release is never rebuilt
# under the same version. So the load appends: each run lists every binary the sources have
# (index.py), subtracts the ones clickhouse_binary_versions already holds, and loads the rest, one
# binary at a time per worker. No staging table and no swap.
#
# THE VERSIONS ROW IS THE LEDGER, and it is written last. A unit that died anywhere before it has
# no row and is loaded again by the next run, so everything before it must be undoable:
#   bytes    a partition per binary, so leftovers go with DROP PARTITION - exact, and no mutation;
#   symbols  a binary is one contiguous range of the sort key, so leftovers are deleted by key, and
#            only when there are any, which is only after a crash.
#
# CHB_JOBS binaries at a time. A binary's byte insert peaks at about 1.6 GiB on the writer with
# 32 M-row blocks - once automatic column statistics are off, which on their own took it to 15 GiB
# and half its CPU (see clickhouse_binary_run). The writer's memory is shared with every other
# load. Each worker's local side is one thread (see below), which is what bounds a binary at about
# 90 s, so throughput comes from running several.

CHB_JOBS="${CHB_JOBS:-4}"
CHB_BLOCK_ROWS="${CHB_BLOCK_ROWS:-32000000}"
export CHB_UA="${CHB_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"

chb_py() { python3 -I "$DATASET_DIR/$1" "${@:2}"; }

# clickhouse_binary_unit <unit.json>: loads one binary. Returns non-zero, having cleaned up after
# itself, if anything did not add up.
clickhouse_binary_unit() {
    local u="$1" major minor patch addendum arch version dir key part
    IFS=$'\t' read -r major minor patch addendum arch version < <(chb_py rows.py fields "$u")
    dir="$WORK_DIR/u/$version-$arch"
    key="version_major = $major AND version_minor = $minor AND version_patch = $patch
         AND version_addendum = $addendum AND arch = '$arch'"
    part="($major, $minor, $patch, $addendum, '$arch')"
    rm -rf "$dir"; mkdir -p "$dir/pkg" "$dir/elf"

    local t0=$SECONDS
    # The package goes into a directory of its own (untrusted data), and the scripts read it by path.
    chb_py fetch.py "$(cat "$u")" "$dir/pkg" || { warn "$version/$arch: the fetch failed"; rm -rf "$dir"; return 1; }
    chb_py elfinfo.py "$dir/pkg/binary" "$dir/elf" || { warn "$version/$arch: could not read the ELF"; rm -rf "$dir"; return 1; }
    local size covered nsym source
    read -r size covered nsym source < <(python3 -I -c '
import json, sys
s = json.load(open(sys.argv[1]))
print(s["file_size"], s["bytes_with_symbol"], s["symbols"], s["symbol_source"])' "$dir/elf/summary.json")
    local t1=$SECONDS

    # Leftovers of an attempt that died before its versions row.
    ch_query "ALTER TABLE \`$DB\`.clickhouse_binary_bytes DROP PARTITION $part $DROP_LIMITS"
    if [ "$(ch_query "SELECT count() FROM \`$DB\`.clickhouse_binary_symbols WHERE $key")" != 0 ]; then
        warn "$version/$arch: removing the symbols of an interrupted attempt"
        ch_query "ALTER TABLE \`$DB\`.clickhouse_binary_symbols DELETE WHERE $key
                  SETTINGS mutations_sync = 2"
    fi

    # THE BYTES. `_row_number` is the row's position in the file, assigned by the reader - which
    # is what makes this correct at any thread count; rowNumberInAllBlocks() is not, once the
    # pipeline goes parallel (measured: a different checksum at 16 threads). Every byte takes the
    # label of the last range starting at or before it, and ranges.tsv starts at 0 and covers the
    # file. The labels are LowCardinality on the right-hand side so that the join replicates
    # dictionary indexes, not 700 million strings.
    #
    # ONE THREAD, ON PURPOSE. The rows then leave in file order, every block the writer receives
    # is already sorted by the key, and the writer skips its sort: measured on 26.11.9.22, 61 s of
    # the writer's 93 s of CPU went into sorting blocks that an 8-thread join had shuffled. The
    # version columns are constants, so the writer adds them rather than receiving 10 bytes of
    # them per row.
    if ! ch_local --max_threads 1 --query "
            SELECT f.offset AS offset, f.byte AS byte, r.symbol AS symbol, r.section AS section
            FROM (SELECT 0 AS k, toUInt64(assumeNotNull(_row_number)) AS offset, byte
                  FROM file('$dir/pkg/binary', RowBinary, 'byte UInt8')) AS f
            ASOF LEFT JOIN (
                  SELECT 0 AS k, start, toLowCardinality(symbol) AS symbol,
                         toLowCardinality(section) AS section
                  FROM file('$dir/elf/ranges.tsv', TabSeparated,
                            'start UInt64, symbol String, section String')) AS r
            ON f.k = r.k AND f.offset >= r.start
            FORMAT Native" \
        | ch --query_id "clickhouse_binary-bytes-$version-$arch" \
             --min_insert_block_size_rows "$CHB_BLOCK_ROWS" --min_insert_block_size_bytes 0 \
             --query "INSERT INTO \`$DB\`.clickhouse_binary_bytes
                      SELECT $major, $minor, $patch, $addendum, '$arch', offset, byte, symbol, section
                      FROM input('offset UInt64, byte UInt8, symbol LowCardinality(String),
                                  section LowCardinality(String)')
                      FORMAT Native"; then
        warn "$version/$arch: the byte insert failed"
        ch_query "ALTER TABLE \`$DB\`.clickhouse_binary_bytes DROP PARTITION $part $DROP_LIMITS" || true
        rm -rf "$dir"; return 1
    fi
    local t2=$SECONDS

    # Three independent checks before anything else is written: the row count against the file
    # size, an order-sensitive checksum of (offset, byte) against the same computed from the file
    # itself, and the symbol coverage against what elfinfo.py measured.
    local want got
    want="$size $(ch_local --query "SELECT sum(cityHash64(toUInt64(assumeNotNull(_row_number)), byte))
                                    FROM file('$dir/pkg/binary', RowBinary, 'byte UInt8')") $covered"
    got="$(ch_query "SELECT count(), sum(cityHash64(offset, byte)), countIf(symbol != '')
                     FROM \`$DB\`.clickhouse_binary_bytes WHERE $key" | tr '\t' ' ')"
    if [ "$want" != "$got" ]; then
        warn "$version/$arch: the bytes do not check out (want $want, got $got)"
        ch_query "ALTER TABLE \`$DB\`.clickhouse_binary_bytes DROP PARTITION $part $DROP_LIMITS" || true
        rm -rf "$dir"; return 1
    fi

    # THE SYMBOLS.
    INSERT_QUERY_ID="clickhouse_binary-symbols-$version-$arch"
    if ! ch_insert_local clickhouse_binary_symbols "
            SELECT toUInt8($major) AS version_major, toUInt8($minor) AS version_minor,
                   toUInt32($patch) AS version_patch, toUInt32($addendum) AS version_addendum,
                   CAST('$arch', 'Enum8(''amd64'' = 1, ''arm64'' = 2)') AS arch,
                   symbol, type, bind, visibility, section, address, size, offset
            FROM file('$dir/elf/symbols.tsv', TabSeparated,
                      'symbol String, type String, bind String, visibility String, section String,
                       address UInt64, size UInt64, offset Nullable(UInt64)')" \
       || [ "$(ch_query "SELECT count() FROM \`$DB\`.clickhouse_binary_symbols WHERE $key")" != "$nsym" ]; then
        warn "$version/$arch: the symbol insert failed or came out short"
        ch_query "ALTER TABLE \`$DB\`.clickhouse_binary_bytes DROP PARTITION $part $DROP_LIMITS" || true
        ch_query "ALTER TABLE \`$DB\`.clickhouse_binary_symbols DELETE WHERE $key SETTINGS mutations_sync = 2" || true
        rm -rf "$dir"; return 1
    fi

    # THE LEDGER, last.
    chb_py rows.py version-row "$u" "$dir/pkg/meta.json" "$dir/elf/summary.json" > "$dir/version.json"
    ch_insert_local clickhouse_binary_versions "
        SELECT * REPLACE (unhex(sha256) AS sha256)
        FROM file('$dir/version.json', JSONEachRow, '$CHB_VERSIONS_STRUCTURE')" \
        || { warn "$version/$arch: could not write the versions row"; rm -rf "$dir"; return 1; }

    log "$version/$arch: $(printf "%'d" "$size") bytes, $(printf "%'d" "$nsym") symbols ($source); fetch+parse $((t1 - t0)) s, bytes $((t2 - t1)) s, total $((SECONDS - t0)) s"
    rm -rf "$dir"
}

clickhouse_binary_run() {
    local man="$WORK_DIR/manifest.jsonl" pending n
    log "listing every ClickHouse binary on packages.clickhouse.com and Docker Hub"
    chb_py index.py "$STATE_DIR" > "$man.tmp"
    mv "$man.tmp" "$man"
    n="$(grep -c . "$man")"
    # A blocked listing must not read as "nothing new". 2,526 binaries on 2026-12-03.
    [ "$n" -ge "${CHB_MIN_BINARIES:-2400}" ] || die "the index lists only $n binaries; refusing to go on"

    ch_query "SELECT version, arch FROM \`$DB\`.clickhouse_binary_versions" > "$WORK_DIR/done.tsv"
    rm -rf "$WORK_DIR/pending" "$WORK_DIR/failed" "$WORK_DIR/stop" "$WORK_DIR/u"
    mkdir -p "$WORK_DIR/failed"
    [ -z "${CHB_ONLY:-}" ] || warn "CHB_ONLY=$CHB_ONLY: loading a sample, not the dataset"
    pending="$(chb_py rows.py pending "$man" "$WORK_DIR/done.tsv" "$WORK_DIR/pending" "${CHB_ONLY:-}")"
    log "$n binaries listed, $(grep -c . "$WORK_DIR/done.tsv") loaded, $pending to load, $CHB_JOBS at a time"
    [ "$pending" -gt 0 ] || return 0

    # Writer-side table settings, applied here rather than in the .sql, which readers attach:
    #  - no automatic column statistics. The server default (`basic, uniq_v2` on every column) cost
    #    46 s of a 132 s byte insert and took its memory from 1.6 GiB to 15 GiB, and a min/max
    #    or a distinct count of a column of bytes helps no query;
    #  - packed parts (one object per part under 1 GiB - a binary's part is 100-500 MiB), which the
    #    writer only applies by default to tables created after its next restart;
    #  - the symbols table's crash cleanup must not wait for twenty free merge slots behind other
    #    datasets' merges.
    local t
    for t in clickhouse_binary_bytes clickhouse_binary_symbols clickhouse_binary_versions; do
        ch_query "ALTER TABLE \`$DB\`.$t MODIFY SETTING auto_statistics_types = '',
                  min_bytes_for_full_part_storage = 1073741824,
                  number_of_free_entries_in_pool_to_execute_mutation = 0"
    done

    # The structure of the versions row as the JSON carries it: the table's own columns, with the
    # SHA256 as hex. Read from the table so the two cannot drift. A Nested column is spelled
    # Array(Tuple(...)): given `Nested(...)` in a file() structure, clickhouse-local reads the
    # JSON's array of objects as an empty array, silently - every section table came out empty in
    # testing - while Array(Tuple) reads it and inserts into the Nested column by name.
    CHB_VERSIONS_STRUCTURE="$(ch_query "
        SELECT arrayStringConcat(groupArray(concat('\`', name, '\` ',
                   if(name = 'sha256', 'String', replaceRegexpOne(type, '^Nested\\\\((.*)\\\\)\$', 'Array(Tuple(\\\\1))')))), ', ')
        FROM (SELECT name, type FROM system.columns
              WHERE database = '$DB' AND table = 'clickhouse_binary_versions' ORDER BY position)")"
    case "$CHB_VERSIONS_STRUCTURE" in
        *Nested*|'') die "could not build the versions structure: $CHB_VERSIONS_STRUCTURE" ;;
    esac
    export CHB_VERSIONS_STRUCTURE

    # Worker k takes every CHB_JOBS-th unit. FIVE FAILURES IN A ROW stop the whole run: one bad
    # package is a warning, but a source that refuses everything would otherwise turn the rest of
    # the queue into warnings and the run into a quiet partial load.
    local k
    for ((k = 0; k < CHB_JOBS; k++)); do
        (
            local f i=0 streak=0
            for f in "$WORK_DIR/pending"/*.json; do
                i=$((i + 1))
                [ $(((i - 1) % CHB_JOBS)) = "$k" ] || continue
                [ ! -e "$WORK_DIR/stop" ] || break
                if clickhouse_binary_unit "$f"; then
                    streak=0
                else
                    cp "$f" "$WORK_DIR/failed/"
                    streak=$((streak + 1))
                    if [ "$streak" -ge 5 ]; then
                        warn "worker $k: five binaries in a row failed; stopping the run"
                        touch "$WORK_DIR/stop"
                    fi
                fi
            done
        ) &
    done
    wait

    local failed
    failed="$(find "$WORK_DIR/failed" -name '*.json' | wc -l)"
    [ ! -e "$WORK_DIR/stop" ] || die "stopped after repeated failures; $failed binaries failed"
    [ "$failed" = 0 ] || die "$failed of $pending binaries failed; the next run retries them"
    log "loaded $pending binaries"
}
