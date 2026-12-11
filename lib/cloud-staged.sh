#!/usr/bin/env bash
# Copying a big, static table out of a ClickHouse Cloud service, one unit of its parts at a time,
# each unit staged on the writer's local disk and checked before it goes into the dataset's table.
#
#     source "$REPO_ROOT/lib/cloud-import.sh"     # cloud_require, cloud_client
#     source "$REPO_ROOT/lib/cloud-staged.sh"
#     CLOUD_PREFIX=AI
#     CS_SRC=fineweb                  # the source table, in $CLOUD_DB
#     CS_DST=fineweb                  # our table
#     CS_SELECT="domainWithoutWWW(url) AS domain, url, ..."   # our columns, from the source's
#     CS_CHECK="sum(cityHash64(url, text))"   # an aggregate over columns both sides hold verbatim
#     CS_SIZE="length(content)"       # what a unit is balanced on; a constant balances on rows
#     CS_UNIT_BYTES=...               # target per unit, in units of CS_SIZE
#     CS_BLOCK_ROWS=... CS_BLOCK_BYTES=...   # how the insert into CS_DST cuts its parts
#     cs_prepare; cs_plan; cs_run_units "$PAR"; cs_verify_total
#
# WHY UNITS OF PARTS. Two of the four tables this was written for (fineweb, datacomp) are ORDER BY
# tuple() at the source, so no key range is cheap there: a WHERE on any column reads that column
# for all 23 billion rows, and since every granule then holds a matching row, the text column
# too. What IS cheap is a part and an offset range in it - `_part = ... AND _part_offset >= lo AND
# _part_offset < hi` prunes to exactly those granules (measured 2026-12-02 on fineweb: 1 M rows in
# 0.76 s, 10 M in 4.35 s, out of a 120 M-row part). That works whatever the source's sort key, so
# the sorted tables (cpp, github_files) use it as well and there is one mechanism.
#
# The price is that a unit has no description on OUR side - our sort key is a different one - so
# nothing can be counted "in the unit's range" in our table, and an interrupted insert cannot be
# cleaned up with a DELETE. Hence the two-phase unit, the same as clickpy's (clickpy/lib.sh,
# cp_load_unit, where it was measured):
#
#   copy:   the unit's rows stream into a stage table in $CS_WORK_DB on the local disk, plain
#           MergeTree in our sort order, no indexes, merges disabled. The stage is counted against
#           the plan and the live source, and CS_CHECK is compared. Then the unit is VERIFIED.
#   insert: one INSERT ... SELECT from the stage into CS_DST carrying insert_deduplication_token
#           '<dst>:<unit>'. The server remembers each committed block as <token>_<n>, so the same
#           insert run again skips what is already in and adds the rest - provided the blocks come
#           out identically, which is why it reads with one thread, in sort order, from a stage
#           whose parts never merge. When it returns, the unit is DONE and the stage is dropped.
#
# THE SOURCE MUST NOT CHANGE. Part names are the plan. A merge or mutation at the source renames
# parts, and a unit naming a vanished part then reads 0 rows instead of its planned count - the
# copy stops with a message rather than continuing, and cs_verify_total compares the totals. The
# owner was asked to leave the four tables alone while the copy runs.

CS_WORK_DB="${CLOUD_STAGE_DB:-cloud_stage}"

cs_key() { ch_query "SELECT sorting_key FROM system.tables WHERE database = '$DB' AND name = '$CS_DST'"; }

# cs_prepare: idempotent. The deduplication window is what makes the insert phase repeatable; it is
# a writer-side setting, and the .sql readers attach does not carry it.
cs_prepare() {
    : "${CS_SRC:?}" "${CS_DST:?}" "${CS_SELECT:?}" "${CS_CHECK:?}"
    ch_query "CREATE DATABASE IF NOT EXISTS \`$CS_WORK_DB\`"
    ch_query "ALTER TABLE \`$DB\`.\`$CS_DST\` MODIFY SETTING non_replicated_deduplication_window = 100000"
    # Packed parts are the writer default since 2026-12-02, but a merge_tree default changed by
    # RELOAD CONFIG is not applied until a restart, and a table created before then writes Full
    # parts. Setting it on the table is harmless either way.
    ch_query "ALTER TABLE \`$DB\`.\`$CS_DST\` MODIFY SETTING min_bytes_for_full_part_storage = 1073741824"
}

# cs_plan: writes $STATE_DIR/units.tsv once (part, lo, hi, rows) and never again - unit ids are
# line numbers. Buckets of CS_BUCKET_ROWS consecutive offsets are packed, within one part, until a
# unit holds CS_UNIT_BYTES of CS_SIZE; a single bucket bigger than that is a unit by itself.
cs_plan() {
    local plan="$STATE_DIR/units.tsv" g="${CS_BUCKET_ROWS:-100000}"
    [ ! -s "$plan" ] || return 0
    log "$CS_DST: planning units of about $CS_UNIT_BYTES (by $CS_SIZE) over the parts of $CLOUD_DB.$CS_SRC"
    mkdir -p "$WORK_DIR"
    cloud_client --query "
        SELECT _part, intDiv(_part_offset, $g) AS b, count(), sum(toUInt64($CS_SIZE))
        FROM \`$CLOUD_DB\`.\`$CS_SRC\` GROUP BY _part, b ORDER BY _part, b FORMAT TSV" > "$WORK_DIR/buckets.tsv" \
        || die "$CS_DST: could not read the source's parts"
    [ -s "$WORK_DIR/buckets.tsv" ] || die "$CS_DST: the source returned no parts"
    awk -F'\t' -v g="$g" -v target="$CS_UNIT_BYTES" '
        function flush() { if (rows > 0) printf "%s\t%d\t%d\t%d\n", part, lo, hi, rows; rows = 0; bytes = 0 }
        {
            if ($1 != part) { flush(); part = $1 }
            # Offsets are dense from 0 in a part, so bucket b covers [b*g, b*g + count).
            if (rows > 0 && bytes + $4 > target) flush()
            if (rows == 0) lo = $2 * g
            hi = $2 * g + $3; rows += $3; bytes += $4
        }
        END { flush() }' "$WORK_DIR/buckets.tsv" > "$plan.tmp"
    # A gap inside a part would mean the offsets are not dense and a range would miss rows.
    awk -F'\t' '$1 == p && $2 != h { bad = 1 } { p = $1; h = $3 } END { exit bad }' "$plan.tmp" \
        || die "$CS_DST: the source's offsets are not contiguous; the plan would miss rows"
    awk -F'\t' '$3 - $2 != $4 { bad = 1 } END { exit bad }' "$plan.tmp" \
        || die "$CS_DST: a unit's row count is not its offset range"
    mv "$plan.tmp" "$plan"
    log "$CS_DST: $(wc -l < "$plan") units over $(cut -f1 "$plan" | sort -u | wc -l) parts, $(awk -F'\t' '{s += $4} END {printf "%d", s}' "$plan") rows"
}

cs_cond() { printf "_part = '%s' AND _part_offset >= %s AND _part_offset < %s" "$1" "$2" "$3"; }
cs_stage() { printf '%s_%s' "$CS_DST" "$1"; }

# cs_load_unit <id> <part> <lo> <hi> <rows>
cs_load_unit() {
    local id="$1" part="$2" lo="$3" hi="$4" rows="$5"
    local done_dir="$STATE_DIR/units.done.d" ok_dir="$STATE_DIR/units.verified.d"
    local cond stage key got want src_check our_check
    mkdir -p "$done_dir" "$ok_dir"
    [ ! -e "$done_dir/$id" ] || return 0
    cond="$(cs_cond "$part" "$lo" "$hi")"
    stage="$(cs_stage "$id")"
    key="$(cs_key)"; [ -n "$key" ] || { warn "no sorting key for $CS_DST"; return 1; }

    if [ ! -e "$ok_dir/$id" ]; then
        ch_query "DROP TABLE IF EXISTS \`$CS_WORK_DB\`.\`$stage\` SYNC" || return 1
        # EMPTY AS SELECT takes the columns and not the indexes: the stage is only read back once,
        # in order, so a text index on it would be built for nothing.
        ch_query "CREATE TABLE \`$CS_WORK_DB\`.\`$stage\` ENGINE = MergeTree ORDER BY ($key)
                  SETTINGS disk = 'default', max_bytes_to_merge_at_max_space_in_pool = 1, max_bytes_to_merge_at_min_space_in_pool = 1
                  EMPTY AS SELECT * FROM \`$DB\`.\`$CS_DST\`" || return 1
        cloud_client --network_compression_method lz4 \
                --query "SELECT $CS_SELECT FROM \`$CLOUD_DB\`.\`$CS_SRC\` WHERE $cond FORMAT Native" \
            | ch --max_insert_threads 1 --min_insert_block_size_rows 0 \
                 --min_insert_block_size_bytes "${CS_STAGE_BLOCK_BYTES:-1073741824}" \
                 --query "INSERT INTO \`$CS_WORK_DB\`.\`$stage\` FORMAT Native" \
            || { warn "$CS_DST unit $id: the copy failed"; return 1; }
        got="$(ch_query "SELECT count() FROM \`$CS_WORK_DB\`.\`$stage\`")"
        if [ "$got" != "$rows" ]; then
            want="$(cloud_client --query "SELECT count() FROM \`$CLOUD_DB\`.\`$CS_SRC\` WHERE $cond")"
            [ "$want" = "$rows" ] || die "$CS_DST unit $id ($cond): the source now has ${want:-?} rows there, the plan $rows - the source's parts have changed; the plan is void"
            warn "$CS_DST unit $id: staged $got rows of $rows"; return 1
        fi
        src_check="$(cloud_client --query "SELECT $CS_CHECK FROM \`$CLOUD_DB\`.\`$CS_SRC\` WHERE $cond")" || return 1
        our_check="$(ch_query "SELECT $CS_CHECK FROM \`$CS_WORK_DB\`.\`$stage\`")" || return 1
        [ -n "$src_check" ] && [ "$src_check" = "$our_check" ] \
            || { warn "$CS_DST unit $id: check $CS_CHECK is '$our_check' here, '$src_check' at the source"; return 1; }
        printf '%s\n' "$got" > "$ok_dir/$id"
    fi

    # CS_BLOCK_ROWS / CS_BLOCK_BYTES cut the blocks, so changing either while a unit is half
    # inserted would make its retry duplicate rows.
    ch_query "INSERT INTO \`$DB\`.\`$CS_DST\` SELECT * FROM \`$CS_WORK_DB\`.\`$stage\` ORDER BY $key
              SETTINGS max_threads = 1, max_insert_threads = 1, max_block_size = 8192, optimize_read_in_order = 1,
                       min_insert_block_size_rows = ${CS_BLOCK_ROWS:-0}, min_insert_block_size_bytes = ${CS_BLOCK_BYTES:-1073741824},
                       insert_deduplicate = 1, insert_deduplication_token = '$CS_DST:$id'" </dev/null \
        || { warn "$CS_DST unit $id: the insert failed; the next attempt adds what is missing"; return 1; }
    touch "$done_dir/$id"
    rm -f "${ok_dir:?}/${id:?}"
    ch_query "DROP TABLE IF EXISTS \`$CS_WORK_DB\`.\`$stage\`"
}

# Most failures are the writer's memory limit, which other loads hold for an hour or more at a
# time; four attempts over 12 minutes gave up 43 github_files units in three days. Eight attempts
# backing off 5, 10, ... 30 minutes span about two and a quarter hours. A retry after a failed
# insert reuses the verified stage, so it costs no new copy.
cs_load_unit_retrying() {
    local n max="${CS_ATTEMPTS:-8}" pause
    for (( n = 1; n <= max; n++ )); do
        cs_load_unit "$@" && return 0
        [ "$n" -lt "$max" ] || break
        pause=$(( n * 300 > 1800 ? 1800 : n * 300 ))
        warn "$CS_DST unit $1: attempt $n failed; retrying in $pause s"
        sleep "$pause"
    done
    return 1
}

# cs_run_units <parallel>: every unit of the plan; non-zero if any is not done at the end.
cs_run_units() {
    local par="$1" plan="$STATE_DIR/units.tsv" i n_total n_done part lo hi rows lines=() t0
    mapfile -t lines < "$plan"
    n_total=${#lines[@]}
    n_done="$(find "$STATE_DIR/units.done.d" -type f 2>/dev/null | wc -l)"
    log "$CS_DST: $n_total units, $n_done done, $par at a time"
    for (( i = 1; i <= n_total; i++ )); do
        [ ! -e "$STATE_DIR/units.done.d/u$i" ] || continue
        IFS=$'\t' read -r part lo hi rows <<<"${lines[i-1]}"
        while [ "$(jobs -rp | wc -l)" -ge "$par" ]; do wait -n || true; done
        # A stop file ends the run cleanly after the units in flight, without killing an insert.
        [ ! -e "$STATE_DIR/stop" ] || { log "$CS_DST: stop file present; not starting more units"; break; }
        ( t0=$SECONDS
          cs_load_unit_retrying "u$i" "$part" "$lo" "$hi" "$rows" \
            && log "$CS_DST unit u$i/$n_total done: $(printf "%'d" "$rows") rows in $(( SECONDS - t0 )) s" \
            || warn "$CS_DST unit u$i: gave up after ${CS_ATTEMPTS:-8} attempts; a re-run retries it" ) </dev/null &
    done
    wait
    n_done="$(find "$STATE_DIR/units.done.d" -type f 2>/dev/null | wc -l)"
    [ "$n_done" = "$n_total" ] || { warn "$CS_DST: $n_done of $n_total units done"; return 1; }
}

# cs_verify_total: our table against the plan and the live source, exactly.
cs_verify_total() {
    local plan_rows src_rows our_rows
    plan_rows="$(awk -F'\t' '{s += $4} END {printf "%d", s}' "$STATE_DIR/units.tsv")"
    src_rows="$(cloud_client --query "SELECT count() FROM \`$CLOUD_DB\`.\`$CS_SRC\`")" || die "$CS_DST: could not count the source"
    our_rows="$(table_rows "$CS_DST")"
    [ "$src_rows" = "$plan_rows" ] || die "$CS_DST: the source has $src_rows rows, the plan $plan_rows - the source changed during the copy"
    [ "$our_rows" = "$src_rows" ] || die "$CS_DST: holds $our_rows rows against the source's $src_rows"
    log "$CS_DST: $(printf "%'d" "$our_rows") rows, matching the source"
}
