# ClickPy (https://clickpy.clickhouse.com) runs on the ClickHouse Cloud service in CLICKPY_CH_*
# (config.env), database `pypi`. Its pipeline exports each day of PyPI's BigQuery download log to
# Parquet in a private GCS bucket and loads it into pypi.pypi; this dataset copies that table and
# builds the aggregates from it here. See README.md for why the bucket and BigQuery are not used.
#
# THE SOURCE IS A PRODUCTION SERVICE. It serves clickpy.clickhouse.com, it is shared with ClickGems,
# and it runs at its memory limit: on 2026-11-28 three of the first eight test reads failed with
# "(total) memory limit exceeded" while using 270 MiB themselves - victims of the service's own
# load, not the cause of it. So every read is capped in threads and memory, and a unit that fails
# is retried rather than fatal. Such a read can also stall for ~80 s before its first row (twice
# on 2026-11-28, then 0.2-0.5 s for the same ranges); that is the service, not the range.

source "$REPO_ROOT/lib/cloud-import.sh"
CLOUD_PREFIX=CLICKPY
CLOUD_DB=pypi

# ZSTD on the wire, not the default LZ4, measured on one day of `requests` (56 M rows, 3.31 GB of
# Native): LZ4 sent 709 MiB, ZSTD 191.5 MiB, in the same server time. That is the difference
# between about 34 TiB and about 9 TiB of egress out of GCP for the history. The price is client
# CPU here - one ZSTD stream decompresses at ~2.6 M rows/s against LZ4's ~5.3 M, and that is
# what bounds a unit's copy (two insert threads instead of one changed 105 s to 97 s on 254 M
# rows) - which parallel units pay for. CLICKPY_WIRE=lz4 doubles the speed of a stream and
# multiplies the egress by 3.7.
cp_cloud() {
    cloud_client --network_compression_method "${CLICKPY_WIRE:-zstd}" \
        --max_threads "${CLICKPY_CLOUD_THREADS:-4}" \
        --max_memory_usage "${CLICKPY_CLOUD_MEMORY:-4000000000}" "$@"
}

# The aggregates, as <table>|<built from>|<SELECT list>|<GROUP BY>. Each is ClickPy's materialized
# view of the same name; see the table's .sql. They are built here, never copied from the source,
# because the source's aggregates do not agree with its own raw table: for clickhouse-connect up to
# 2026-11-26 every one of them was 33,272 to 61,608 downloads off the raw count of 415 M, each by a
# different amount.
#
# CP_AGGS have a date column and are built per unit, from the unit's staged raw rows. Only the
# finest of each family reads the raw rows (`raw`); the rest are sums over one of those, which hold
# about 1% as many rows. Order matters - a table is built before anything built from it.
CP_AGGS=(
    "clickpy_pypi_downloads_per_day_by_version_by_installer_by_type_by_country|raw|project, version, date, installer, type, country_code, count() AS count|project, version, date, installer, type, country_code"
    "clickpy_pypi_downloads_per_day_by_version_by_python_by_country|raw|date, project, version, python_minor, country_code, count() AS count|date, project, version, python_minor, country_code"
    "clickpy_pypi_downloads_per_day_by_version_by_system_by_country|raw|date, project, version, system, country_code, count() AS count|date, project, version, system, country_code"
    "clickpy_pypi_downloads_per_day_by_version_by_python|clickpy_pypi_downloads_per_day_by_version_by_python_by_country|date, project, version, python_minor, sum(count) AS count|date, project, version, python_minor"
    "clickpy_pypi_downloads_per_day_by_version_by_system|clickpy_pypi_downloads_per_day_by_version_by_system_by_country|date, project, version, system, sum(count) AS count|date, project, version, system"
    "clickpy_pypi_downloads_per_day_by_version_by_installer_by_type|clickpy_pypi_downloads_per_day_by_version_by_installer_by_type_by_country|project, version, date, installer, type, sum(count) AS count|project, version, date, installer, type"
    "clickpy_pypi_downloads_per_day_by_version_by_country|clickpy_pypi_downloads_per_day_by_version_by_installer_by_type_by_country|date, project, version, country_code, sum(count) AS count|date, project, version, country_code"
    "clickpy_pypi_downloads_per_day_by_version_by_file_type|clickpy_pypi_downloads_per_day_by_version_by_installer_by_type_by_country|date, project, version, type, sum(count) AS count|date, project, version, type"
    "clickpy_pypi_downloads_per_day_by_version|clickpy_pypi_downloads_per_day_by_version_by_installer_by_type|date, project, version, sum(count) AS count|date, project, version"
    "clickpy_pypi_downloads_per_day|clickpy_pypi_downloads_per_day_by_version|date, project, sum(count) AS count|date, project"
)

# CP_TOTALS have no date, so a unit's share of them cannot be told apart - a project split into
# date ranges adds to the same row from several units - and an insert of it could be neither
# verified nor repaired by range. They are rebuilt whole from the finished daily tables instead, at
# the end of populate and after every update (cp_rebuild_totals).
CP_TOTALS=(
    "clickpy_pypi_downloads|clickpy_pypi_downloads_per_day|project, sum(count) AS count|project"
    "clickpy_pypi_downloads_by_version|clickpy_pypi_downloads_per_day_by_version|project, version, sum(count) AS count|project, version"
    "clickpy_pypi_downloads_per_month|clickpy_pypi_downloads_per_day|toStartOfMonth(date) AS month, project, sum(count) AS count|month, project"
    "clickpy_pypi_downloads_max_min|clickpy_pypi_downloads_per_day|project, max(date) AS max_date, min(date) AS min_date|project"
)

# A unit of work is a range of the raw table's sort key: a half-open range of project, and a closed
# range of date. It is written as four fields, `-` meaning open: <lo hex> <hi hex> <from> <to>.
# Hex because project names are bytes and a unit file is TSV; a TSV read with IFS=$'\t' would
# also collapse empty fields, hence `-` rather than nothing.
cp_cond() {
    local lo="$1" hi="$2" dlo="$3" dhi="$4" c=""
    [ "$lo" = - ] || c="$c AND project >= unhex('$lo')"
    [ "$hi" = - ] || c="$c AND project < unhex('$hi')"
    [ "$dlo" = - ] || c="$c AND date >= '$dlo'"
    [ "$dhi" = - ] || c="$c AND date <= '$dhi'"
    c="${c# AND }"
    printf '%s' "${c:-1}"
}

# cp_pack <target rows> <date from> <date to>  <  "hex(project)<TAB>rows" sorted by project
# Packs projects into ranges of about <target rows>. The ranges are contiguous and cover the whole
# key space - from the open bottom to the open top, including names the counts do not mention - so
# a row of the raw table belongs to exactly one unit whatever the counts got wrong. A project
# bigger than the target gets a range of its own, [p, p || 0x00), which is exactly p, and is
# printed as BIG so the caller can split it by date.
cp_pack() {
    awk -F'\t' -v T="$1" -v D0="$2" -v D1="$3" '
        BEGIN { OFS = "\t"; lo = "-"; acc = 0 }
        $2 >= T {
            if (lo != $1) print lo, $1, D0, D1
            print "BIG", $1, D0, D1
            lo = $1 "00"; acc = 0; next
        }
        acc > 0 && acc + $2 > T { print lo, $1, D0, D1; lo = $1; acc = 0 }
        { acc += $2 }
        END { print lo, "-", D0, D1 }'
}

# cp_split_big <target rows>  <  "hex(project)<TAB>date<TAB>rows" sorted by project, date
# Splits each big project into date ranges of about <target rows>: the first open at the bottom,
# the last open at the top, so every day of the project is in one of them. The caller's date
# bounds are applied on top by the unit's own range.
cp_split_big() {
    awk -F'\t' -v T="$1" '
        BEGIN { OFS = "\t" }
        function flush_last() { if (p != "") print p, p "00", from, "-" }
        $1 != p { flush_last(); p = $1; from = "-"; acc = 0 }
        acc > 0 && acc + $3 > T { print p, p "00", from, prev; from = $2; acc = 0 }
        { acc += $3; prev = $2 }
        END { flush_last() }'
}

# The four-field unit with the caller's date bounds folded in: a split's open ends are bounded by
# the run's own range, so a populate unit never reaches past the cutoff.
cp_bound() {
    awk -F'\t' -v D0="$1" -v D1="$2" 'BEGIN { OFS = "\t" } {
        if ($3 == "-") $3 = D0; if ($4 == "-") $4 = D1; print }'
}

# cp_tables -> every table a unit writes, raw first; cp_stage <table> <id> -> its stage's name
cp_tables() { echo clickpy_pypi; local a; for a in "${CP_AGGS[@]}"; do echo "${a%%|*}"; done; }
CP_WORK_DB="${CLICKPY_WORK_DB:-clickpy_work}"
cp_stage() { printf '%s_%s' "$1" "$2"; }
cp_key() { ch_query "SELECT sorting_key FROM system.tables WHERE database = '$DB' AND name = '$1'"; }
table_exists_in() { [ "$(ch_query "EXISTS TABLE \`$1\`.\`$2\`")" = 1 ]; }

# cp_prepare: once per run. The work database holds the per-unit stages, on the writer's local
# disk; the dataset's tables get writer-side settings that the .sql files readers attach do not
# carry and do not need. All idempotent, and all best-effort with a short lock timeout: a table
# that is busy keeps the setting it has, and the run goes on. A repair DELETE may take any free slot
# of the merge pool, which other datasets' merges keep nearly full.
#
# The deduplication window is NOT touched here. Retries no longer rely on it - every insert sets
# insert_deduplicate = 0 and cp_load_unit deletes an interrupted unit's rows instead - and changing
# it is ruinous on this disk: the log had left about one R2 object per committed block, and setting
# the window to 0 on clickpy_pypi on 2026-12-03 made one ALTER delete them one at a time, ~1 a
# second, holding the run for 11 hours (129,471 deletes in). That ALTER was left to finish.
cp_prepare() {
    local t
    ch_query "CREATE DATABASE IF NOT EXISTS \`$CP_WORK_DB\`"
    # Packed parts below 1 GiB uncompressed, Wide inside: the collection's default since 2026-12-02,
    # set here as well because this dataset's insert speed depends on it. On the writer every S3
    # request waits in one shared upload pool, and that queue, not CPU or bandwidth, is what an
    # insert spends its time in: four raw slices on 2026-12-02 spent 1,585 s in S3 writes against
    # 57 s of CPU, 2,912 requests for 52 parts. A packed part is one object, so 16 M rows in four
    # parts took 12 S3 writes against 222 for Wide, and a read of one column still fetched only that
    # column's ranges (792 KiB, as from Wide; Compact downloads the whole part).
    for t in $(cp_tables); do
        ch_query "ALTER TABLE \`$DB\`.\`$t\` MODIFY SETTING number_of_free_entries_in_pool_to_execute_mutation = 0, min_bytes_for_full_part_storage = 1073741824" \
            --lock_acquire_timeout 30 >/dev/null 2>&1 || warn "$t: could not change its settings now (busy); keeping what it has"
    done
    # The raw table during the backfill: merges capped at 5 GiB, and no too-many-parts backpressure.
    # A 70 GiB merge ran 11 h at 41% on 2026-12-04 and held every part a repair DELETE needed, so
    # merges stay short until the load is done. With the cap, merges cannot keep up with the
    # inserts on this CPU-starved writer, and on 2026-12-10 clickpy_pypi reached 3,003 active parts
    # of 423 MiB on average: past parts_to_throw_insert, so every insert failed with TOO_MANY_PARTS,
    # 164 units gave up over two days, and the load stood still. The limit only applies while the
    # average part is under max_avg_part_size_for_too_many_parts (1 GiB); at 256 MiB it is off for
    # parts this size. Both are for the backfill; lift the cap afterwards so merges consolidate.
    ch_query "ALTER TABLE \`$DB\`.clickpy_pypi MODIFY SETTING max_bytes_to_merge_at_max_space_in_pool = 5368709120, max_avg_part_size_for_too_many_parts = 268435456" \
        --lock_acquire_timeout 30 >/dev/null 2>&1 || warn "clickpy_pypi: could not set the backfill merge settings now (busy)"
    # Merged-away parts are kept for a day collection-wide (old_parts_lifetime in writer.yaml) so a
    # reader's day-old part list never names a part that is gone. While the backfill runs nothing
    # here is published, and the day is what made inserts crawl: on 2026-12-02 clickpy_pypi held
    # 59,493 outdated parts beside 988 active ones, every commit and every count() waited on the
    # parts lock over all of them, and raw slices spent 81% of their time in PartsLockWait. So the
    # tables keep outdated parts for ten minutes until populate is done, then go back to the
    # server's day before anything is published.
    local keep="MODIFY SETTING old_parts_lifetime = 600"
    [ -z "$(state_get populated)" ] || keep="RESET SETTING old_parts_lifetime"
    for t in $(ch_query "SELECT name FROM system.tables WHERE database = '$DB' AND name LIKE 'clickpy\\_%'
                         AND engine LIKE '%MergeTree' AND name NOT LIKE '%staging%'"); do
        ch_query "ALTER TABLE \`$DB\`.\`$t\` $keep" --lock_acquire_timeout 30 >/dev/null 2>&1 || true
    done
}

# cp_load_unit <id> <lo> <hi> <from> <to>
#
# One unit, in two phases separated by a mark.
#
#   copy:   the raw rows come out of the source into a stage in the work database, on the writer's
#           local disk, and are counted against the source; every aggregate of CP_AGGS is built
#           from them into a stage of its own and checked to sum to the raw count. Then the unit is
#           marked VERIFIED. Nothing of the dataset is touched, so a failure here costs only the
#           stages, which the next attempt drops.
#   insert: whatever an interrupted attempt left of the unit in a table is deleted first; then each
#           aggregate stage goes into its table with one INSERT, and the raw stage with
#           CLICKPY_SLICES of them over fixed ranges, all side by side; each table's rows in the
#           unit's range are then counted against the stage and the table is marked. A count that
#           does not match is retried the same way. When all are in, the unit is marked DONE and
#           its stages are dropped.
#
# The stages are local because the dataset's disk is R2, and on R2 everything a stage needs is
# slow: on 2026-11-28 a unit of 863 M rows staged there spent 10 min in OPTIMIZE, 5-6 min on each
# GROUP BY, 15-28 s on each CREATE TABLE and 2-3 min on each of fifteen one-part MOVE PARTITIONs -
# 1 h 45 min in all, against seconds for the same aggregates on the local disk.
#
# A unit not verified whose range already has rows in clickpy_pypi stops the load: a lost state
# directory or two runs at once, and copying it again would double the range.
cp_load_unit() {
    local id="$1" lo="$2" hi="$3" dlo="$4" dhi="$5"
    local done_dir="$STATE_DIR/units.done.d" ok_dir="$STATE_DIR/units.verified.d" in_dir="$STATE_DIR/units.inserted.d"
    local cond raw want got t s spec sel grp have from key
    mkdir -p "$done_dir" "$ok_dir" "$in_dir"
    [ ! -e "$done_dir/$id" ] || return 0
    cond="$(cp_cond "$lo" "$hi" "$dlo" "$dhi")"
    raw="$(cp_stage clickpy_pypi "$id")"

    if [ ! -e "$ok_dir/$id" ]; then
        have="$(ch_query "SELECT count() FROM \`$DB\`.clickpy_pypi WHERE $cond")" || return 1
        [ "$have" = 0 ] || die "unit $id ($cond): clickpy_pypi already has $have rows in a range not marked verified - a lost state dir or a second run; refusing to copy it again"
        for t in $(cp_tables); do ch_query "DROP TABLE IF EXISTS \`$CP_WORK_DB\`.\`$(cp_stage "$t" "$id")\`"; done

        want="$(cp_cloud --query "SELECT count() FROM \`$CLOUD_DB\`.pypi WHERE $cond")" || return 1
        [ -n "$want" ] || return 1
        if [ "$want" = 0 ]; then touch "$done_dir/$id"; return 0; fi

        # Plain MergeTree in the dataset table's order, on the local disk, and never merged: the
        # two merge limits of one byte keep every part as it was inserted, which the insert needs.
        for t in $(cp_tables); do
            key="$(cp_key "$t")"; [ -n "$key" ] || { warn "no sorting key for $t"; return 1; }
            ch_query "CREATE TABLE \`$CP_WORK_DB\`.\`$(cp_stage "$t" "$id")\` ENGINE = MergeTree ORDER BY ($key)
                      SETTINGS disk = 'default', max_bytes_to_merge_at_max_space_in_pool = 1, max_bytes_to_merge_at_min_space_in_pool = 1
                      EMPTY AS SELECT * FROM \`$DB\`.\`$t\`" || return 1
        done

        # The copy is CLICKPY_READ_STREAMS connections side by side, each a range of the source's
        # own sort key (project, date), so each reads only its own granules and the source does no
        # more work than one stream would. One stream is bound at ~2.5 M rows/s by decompressing
        # ZSTD here, and after packed parts the copy was the longest phase of a unit (8-13 min of
        # ~25). The ranges are cut from the source's per-day counts, which only shape them: the
        # cuts are contiguous and open at both ends, and the total is checked against the source's
        # own count of the unit, exactly. The stage takes the streams' parts in whatever order they
        # land; it is never merged and the insert phase reads it in sort order, so that is fine.
        local cuts=() k nst="${CLICKPY_READ_STREAMS:-3}" sub pids=() p failed=0
        if [ "$nst" -gt 1 ]; then
            # Each (project, date) falls in bucket intDiv(running share * N); a cut is the last key
            # of every bucket but the last, and a stream takes the keys after one cut up to the next.
            mapfile -t cuts < <(cp_cloud --query "
                SELECT hex(m.1), m.2 FROM (
                    SELECT intDiv(run * $nst - 1, tot) AS b, max((p, d)) AS m FROM (
                        SELECT p, d, sum(c) OVER (ORDER BY p, d ROWS UNBOUNDED PRECEDING) AS run, sum(c) OVER () AS tot
                        FROM (SELECT project AS p, date AS d, sum(count) AS c FROM \`$CLOUD_DB\`.pypi_downloads_per_day
                              WHERE $cond GROUP BY p, d))
                    GROUP BY b HAVING b < $nst - 1 ORDER BY b)
                FORMAT TSV") || cuts=()
        fi
        for (( k = 0; k <= ${#cuts[@]}; k++ )); do
            sub="$cond"
            [ "$k" = 0 ] || sub="$sub AND (project, date) > (unhex('${cuts[k-1]%%$'\t'*}'), toDate('${cuts[k-1]#*$'\t'}'))"
            [ "$k" = ${#cuts[@]} ] || sub="$sub AND (project, date) <= (unhex('${cuts[k]%%$'\t'*}'), toDate('${cuts[k]#*$'\t'}'))"
            ( CLICKPY_CLOUD_THREADS="${CLICKPY_STREAM_THREADS:-2}" \
                cp_cloud --query "SELECT * FROM \`$CLOUD_DB\`.pypi WHERE $sub FORMAT Native" \
                | ch --max_insert_threads 1 --min_insert_block_size_rows 0 \
                     --min_insert_block_size_bytes "${CLICKPY_INSERT_BLOCK_BYTES:-536870912}" \
                     --query "INSERT INTO \`$CP_WORK_DB\`.\`$raw\` FORMAT Native" ) </dev/null &
            pids+=("$!")
        done
        for p in "${pids[@]}"; do wait "$p" || failed=1; done
        [ "$failed" = 0 ] || { warn "unit $id: the copy failed (one of ${#pids[@]} streams)"; return 1; }
        got="$(ch_query "SELECT count() FROM \`$CP_WORK_DB\`.\`$raw\`")"
        [ "$got" = "$want" ] || { warn "unit $id: copied $got rows in ${#pids[@]} streams, the source has $want"; return 1; }

        # In waves: every aggregate whose source is already built goes at once - the three that
        # read the raw rows, then what is summed from them, and so on. Each is checked to sum to
        # the raw count before anything is built from it.
        local built=" raw " wave todo=("${CP_AGGS[@]}") rest
        while [ ${#todo[@]} -gt 0 ]; do
            wave=(); rest=()
            for spec in "${todo[@]}"; do
                IFS='|' read -r t from sel grp <<<"$spec"
                if [[ "$built" == *" $from "* ]]; then wave+=("$spec"); else rest+=("$spec"); fi
            done
            [ ${#wave[@]} -gt 0 ] || { warn "unit $id: aggregates left whose source is never built: ${rest[*]%%|*}"; return 1; }
            pids=(); failed=0
            for spec in "${wave[@]}"; do
                IFS='|' read -r t from sel grp <<<"$spec"
                [ "$from" = raw ] && from="$raw" || from="$(cp_stage "$from" "$id")"
                ch_query "INSERT INTO \`$CP_WORK_DB\`.\`$(cp_stage "$t" "$id")\` SELECT $sel FROM \`$CP_WORK_DB\`.\`$from\` GROUP BY $grp
                          SETTINGS optimize_aggregation_in_order = 1, max_threads = 4" </dev/null &
                pids+=("$!")
            done
            for p in "${pids[@]}"; do wait "$p" || failed=1; done
            [ "$failed" = 0 ] || { warn "unit $id: building an aggregate failed"; return 1; }
            for spec in "${wave[@]}"; do
                t="${spec%%|*}"
                have="$(ch_query "SELECT sum(count) FROM \`$CP_WORK_DB\`.\`$(cp_stage "$t" "$id")\`")"
                [ "$have" = "$got" ] || { warn "unit $id: $t sums to $have, the raw rows are $got"; return 1; }
                built="$built$t "
            done
            todo=("${rest[@]}")
        done
        for t in $(cp_tables); do rm -f "${in_dir:?}/${id:?}.$t"; done
        # The raw rows go in as CLICKPY_SLICES inserts side by side, each a range of the stage's
        # (project, date) cut at equal row counts. The cut points are taken once, here, and kept in
        # the verified mark beside the row count, so a retry cuts exactly where the first run did.
        #
        # Two slices of 8 M-row parts, not four of 4 M. A table commits its parts one at a time
        # under its parts lock, and on this disk a commit holds that lock for R2 round trips: 191 ms
        # a part on an idle scratch table, 345 ms with the deduplication log, ~1.4 s under the real
        # load on 2026-12-02, when raw slices spent 78% of their time waiting for it. So for
        # clickpy_pypi the lever is fewer, larger parts, not more streams; 2 x 8 M holds the same
        # memory as 4 x 4 M, and an 8 M-row part (~720 MB uncompressed) is still packed.
        local n_sl="${CLICKPY_SLICES:-2}"
        printf '%s\n' "${CLICKPY_SLICE_PART_ROWS:-8388608}" > "$ok_dir/$id.rows"
        {
            printf '%s\n' "$got"
            [ "$n_sl" -le 1 ] || ch_query "
                SELECT hex(project), date FROM (
                    SELECT project, date, rowNumberInAllBlocks() AS r
                    FROM (SELECT project, date FROM \`$CP_WORK_DB\`.\`$raw\` ORDER BY project, date))
                WHERE r IN (SELECT intDiv($got * number, $n_sl) FROM numbers(1, $n_sl - 1))
                ORDER BY project, date FORMAT TSV"
        } > "$ok_dir/$id.tmp" || { warn "unit $id: could not cut the raw rows into slices"; return 1; }
        mv "$ok_dir/$id.tmp" "$ok_dir/$id"
    fi

    got="$(head -1 "$ok_dir/$id")"
    local jobs_list=() b=() k slice_rows before e
    slice_rows="$(cat "$ok_dir/$id.rows" 2>/dev/null || echo 8388608)"
    mapfile -t b < <(tail -n +2 "$ok_dir/$id")

    # A retry starts from nothing, table by table. Whatever an interrupted attempt left of this unit
    # in a table is deleted before the table is inserted again, and the deletion is checked. This
    # replaced insert_deduplication_token, which did not hold: on 2026-12-03 units p333 and p334,
    # interrupted mid-insert and run again with the same tokens and the same blocks, wrote every
    # block a second time - a slice that had finished 56 s earlier re-wrote all 419,918,007 rows, two
    # blocks of ~100 recognised - and 579 M rows were doubled (the check below caught both). The
    # cause was not found: the same pattern killed and resumed on a test table deduplicated exactly,
    # and an ALTER of the table's settings between runs does not reset the log. Deleting a range is
    # rare (it takes an interruption) and correct whatever came before.
    for t in $(cp_tables); do
        [ ! -e "$in_dir/$id.$t" ] || continue
        s="$(cp_stage "$t" "$id")"
        e="$(ch_query "EXISTS TABLE \`$CP_WORK_DB\`.\`$s\`")" || return 1
        [ "$e" = 1 ] || die "unit $id: verified, but its stage $CP_WORK_DB.$s is gone; $t may hold part of the unit - repair by hand"
        before="$(ch_query "SELECT count() FROM \`$DB\`.\`$t\` WHERE $cond")" || return 1
        [ -n "$before" ] || return 1
        if [ "$before" != 0 ]; then
            warn "unit $id: $t holds $before rows of the unit from an interrupted attempt; deleting them before inserting again"
            ch_query "DELETE FROM \`$DB\`.\`$t\` WHERE $cond SETTINGS lightweight_deletes_sync = 2" --max_execution_time 0 || return 1
            before="$(ch_query "SELECT count() FROM \`$DB\`.\`$t\` WHERE $cond")" || return 1
            [ "$before" = 0 ] || { warn "unit $id: $t still holds $before rows of the unit after the DELETE"; return 1; }
        fi
        if [ "$t" != clickpy_pypi ] || [ ${#b[@]} -eq 0 ]; then
            jobs_list+=("$t||${CLICKPY_PART_ROWS:-8388608}")
        else
            for (( k = 0; k <= ${#b[@]}; k++ )); do
                local c=""
                [ "$k" = 0 ] || c="(project, date) >= (unhex('${b[k-1]%%$'\t'*}'), toDate('${b[k-1]#*$'\t'}'))"
                [ "$k" = ${#b[@]} ] || c="${c:+$c AND }(project, date) < (unhex('${b[k]%%$'\t'*}'), toDate('${b[k]#*$'\t'}'))"
                jobs_list+=("$t|$c|$slice_rows")
            done
        fi
    done

    # Side by side, at most CLICKPY_INSERT_PARALLEL at a time - each table commits on its own parts
    # lock, so the aggregates go in alongside the raw slices without waiting on them. Waited for by
    # PID, not with `wait -n`: that reaps any child of the shell, and a caller's unrelated background
    # job ending badly would read as a failed insert.
    local spec_j where rows failed=0 pids=() p alive
    for spec_j in "${jobs_list[@]}"; do
        IFS='|' read -r t where rows <<<"$spec_j"
        while :; do
            alive=0; for p in "${pids[@]}"; do ! kill -0 "$p" 2>/dev/null || alive=$((alive + 1)); done
            [ "$alive" -ge "${CLICKPY_INSERT_PARALLEL:-4}" ] || break
            sleep 2
        done
        s="$(cp_stage "$t" "$id")"; key="$(cp_key "$t")"
        ch_query "INSERT INTO \`$DB\`.\`$t\` SELECT * FROM \`$CP_WORK_DB\`.\`$s\` ${where:+WHERE $where} ORDER BY $key
                  SETTINGS max_threads = 1, max_insert_threads = 1, max_block_size = 65536, optimize_read_in_order = 1,
                           min_insert_block_size_rows = $rows, min_insert_block_size_bytes = 0, insert_deduplicate = 0" </dev/null &
        pids+=("$!")
    done
    for p in "${pids[@]}"; do wait "$p" || failed=1; done
    [ "$failed" = 0 ] || { warn "unit $id: an insert failed; the next attempt deletes what it left and inserts again"; return 1; }

    # A count that does not match is a retry, not a stop: the next attempt deletes the range and
    # inserts it again, so nothing here needs a person any more.
    for t in $(cp_tables); do
        [ ! -e "$in_dir/$id.$t" ] || continue
        if [ "$t" = clickpy_pypi ]; then
            have="$(ch_query "SELECT count() FROM \`$DB\`.\`$t\` WHERE $cond")" || return 1
        else
            have="$(ch_query "SELECT sum(count) FROM \`$DB\`.\`$t\` WHERE $cond")" || return 1
        fi
        [ "$have" = "$got" ] || { warn "unit $id: $t holds [$have] in the unit's range after the insert, the stage $got; the next attempt deletes and inserts again"; return 1; }
        touch "$in_dir/$id.$t"
    done
    touch "$done_dir/$id"
    rm -f "${ok_dir:?}/${id:?}" "${ok_dir:?}/${id:?}.rows"
    # Not SYNC: on the busy writer a synchronous drop of a local stage waited 1-4 minutes each,
    # longer than the unit's whole insert phase. The name is free at once either way.
    for t in $(cp_tables); do
        rm -f "${in_dir:?}/${id:?}.$t"
        ch_query "DROP TABLE IF EXISTS \`$CP_WORK_DB\`.\`$(cp_stage "$t" "$id")\`"
    done
}

# cp_rebuild_totals: CP_TOTALS, rebuilt whole from the daily tables and swapped in. The daily table
# is checked against the raw table first - its sum is the number of rows clickpy_pypi must hold -
# so the totals are never built from a daily table that is short or doubled.
cp_rebuild_totals() {
    local raw_rows day_rows spec t from sel grp have
    raw_rows="$(table_rows clickpy_pypi)"
    day_rows="$(ch_query "SELECT sum(count) FROM \`$DB\`.clickpy_pypi_downloads_per_day")"
    [ "$day_rows" = "$raw_rows" ] || die "clickpy_pypi_downloads_per_day sums to $day_rows, clickpy_pypi holds $raw_rows; not rebuilding the totals from it"
    for spec in "${CP_TOTALS[@]}"; do
        IFS='|' read -r t from sel grp <<<"$spec"
        create_staging "$t" >/dev/null
        ch_query "INSERT INTO \`$DB\`.\`${t}_staging\` SELECT $sel FROM \`$DB\`.\`$from\` GROUP BY $grp
                  SETTINGS max_threads = 8" || die "rebuilding $t failed"
        if [ "$t" = clickpy_pypi_downloads_max_min ]; then
            have="$(ch_query "SELECT (SELECT count() FROM \`$DB\`.\`${t}_staging\`) = (SELECT count() FROM \`$DB\`.clickpy_pypi_downloads)")"
            [ "$have" = 1 ] || die "$t: not one row per project of clickpy_pypi_downloads"
        else
            have="$(ch_query "SELECT sum(count) FROM \`$DB\`.\`${t}_staging\`")"
            [ "$have" = "$raw_rows" ] || die "$t sums to $have, clickpy_pypi holds $raw_rows"
        fi
        replace_from_staging "$t"
        log "$t rebuilt: $(printf "%'d" "$(table_rows "$t")") rows"
    done
}

# cp_load_unit_retrying <id> <lo> <hi> <from> <to>
# The source kills reads when the service as a whole runs out of memory, whoever caused it, so a
# failed unit is tried again a few times before the run gives up on it.
cp_load_unit_retrying() {
    local n
    for n in 1 2 3 4; do
        cp_load_unit "$@" && return 0
        warn "unit $1: attempt $n failed; retrying in $(( n * 120 )) s"
        sleep $(( n * 120 ))
    done
    return 1
}

# cp_run_units <units file> <parallel> <prefix> -> loads every unit in the file, the id of a unit
# being <prefix><line number>; returns non-zero if any is not done at the end. The file must never
# change once a unit of it has run - ids are positions.
cp_run_units() {
    local f="$1" par="$2" prefix="$3" i lo hi dlo dhi n_total n_done lines=()
    mapfile -t lines < "$f"
    n_total=${#lines[@]}
    for (( i = 1; i <= n_total; i++ )); do
        [ ! -e "$STATE_DIR/units.done.d/$prefix$i" ] || continue
        IFS=$'\t' read -r lo hi dlo dhi <<<"${lines[i-1]}"
        while [ "$(jobs -rp | wc -l)" -ge "$par" ]; do wait -n || true; done
        ( cp_load_unit_retrying "$prefix$i" "$lo" "$hi" "$dlo" "$dhi" \
            && log "unit $prefix$i/$n_total done: $(cp_cond "$lo" "$hi" "$dlo" "$dhi" | cut -c1-160)" \
            || warn "unit $prefix$i: gave up after four attempts" ) </dev/null &
    done
    wait
    n_done=0
    for (( i = 1; i <= n_total; i++ )); do [ ! -e "$STATE_DIR/units.done.d/$prefix$i" ] || n_done=$((n_done + 1)); done
    [ "$n_done" = "$n_total" ] || { warn "$n_done of $n_total units of $prefix done"; return 1; }
}

# cp_refresh_small: the tables that are not downloads, replaced whole. ClickPy itself reloads
# `projects` from BigQuery every day and swaps it in with EXCHANGE TABLES, so a count taken before
# a copy can belong to the table that was swapped out during it; the count is taken after, and a
# mismatch is one retry.
cp_refresh_small() {
    local t src want got try
    for t in projects countries; do
        for try in 1 2; do
            src="clickpy_$t"
            create_staging "$src" >/dev/null
            cp_cloud --query "SELECT * FROM \`$CLOUD_DB\`.\`$t\` FORMAT Native" \
                | ch --query "INSERT INTO \`$DB\`.\`${src}_staging\` FORMAT Native" || die "copying $t failed"
            want="$(cp_cloud --query "SELECT count() FROM \`$CLOUD_DB\`.\`$t\`")" || die "counting $t at the source failed"
            got="$(table_rows "${src}_staging")"
            [ "$got" = "$want" ] && break
            warn "$t: copied $got rows, the source now has $want; once more"
        done
        [ "$got" = "$want" ] || die "$t: copied $got rows, the source has $want"
        replace_from_staging "$src"
        log "$src: $(printf "%'d" "$got") rows"
    done

    # ClickPy's own expression, per upload; the most recent upload that has a GitHub URL wins. The
    # project is the PEP 503 normalised name - lower case, runs of -_. as one - because that is
    # what clickpy_pypi.project holds and the uploaded name is not: 111,538 of 831,166 distinct
    # names in projects have a capital, an underscore or a dot, and none of the 2.47 M download
    # names do. ClickPy keys this table on the uploaded name, so its join misses those.
    create_staging clickpy_project_to_repo_name >/dev/null
    ch_query "INSERT INTO \`$DB\`.clickpy_project_to_repo_name_staging
        SELECT project, argMax(repo, upload_time) FROM (
            SELECT lower(replaceRegexpAll(name, '[-_.]+', '-')) AS project, upload_time,
                   regexpExtract(arrayFilter(l -> (l LIKE '%https://github.com/%'), arrayConcat(project_urls, [home_page]))[1],
                                 '.*https://github\\\\.com/([^/]+/[^/]+)') AS repo
            FROM \`$DB\`.clickpy_projects
            WHERE length(arrayFilter(l -> (l LIKE '%https://github.com/%'), arrayConcat(project_urls, [home_page]))) >= 1)
        GROUP BY project" || die "building clickpy_project_to_repo_name failed"
    replace_from_staging clickpy_project_to_repo_name
    log "clickpy_project_to_repo_name: $(printf "%'d" "$(table_rows clickpy_project_to_repo_name)") rows"
}
