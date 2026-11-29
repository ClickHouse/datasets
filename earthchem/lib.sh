# PetDB 2.0 (EarthChem), read whole from its search API and swapped in as a unit.
#
# The API pages through every analysis in batchId order with a cursor (see fetch.py). A batchId is
# 32 hex characters, so the load is cut into 256 shards by its first two, each read independently
# - about 2,950 analyses and one or two requests apiece. A request takes 13-23 s whatever its size,
# so the whole of PetDB is roughly 260 requests, about forty minutes at two at a time.
#
# Every shard goes into one pair of staging tables, created once by the parent before the workers
# start. The insert of a shard is a few megabytes and takes seconds, so its query id - fixed per
# run and shard - is enough to undo it: drop_parts_of runs before the insert as well as after a
# failure, and the shard's ledger file is written only once the insert has been counted. A run that
# dies keeps its staging tables and its ledger, and the next run picks up the shards still missing.
# Only when every shard is in, and the totals pass the checks in earthchem_swap, do the staging
# tables replace the published ones.
#
#   EARTHCHEM_JOBS=2            shards in flight (default 2: two requests at a time)
#   EARTHCHEM_SHARDS="ab ff"    only these shards - smoke tests. The completeness check then
#                               cannot pass, so such a run never swaps; it stops after staging.

EARTHCHEM_JOBS="${EARTHCHEM_JOBS:-2}"
EARTHCHEM_RUN_DIR="$STATE_DIR/reload"
EARTHCHEM_BLOCK_MARKER="$EARTHCHEM_RUN_DIR/blocked"
EARTHCHEM_A_STAGE=earthchem_analyses_staging
EARTHCHEM_V_STAGE=earthchem_values_staging

earthchem_fetch() { python3 -I "$DATASET_DIR/fetch.py" "$@"; }

earthchem_all_shards() { local i; for i in $(seq 0 255); do printf '%02x\n' "$i"; done; }

# earthchem_load_shard <prefix>  (a worker; runs under xargs)
earthchem_load_shard() {
    local p="$1" out rc=0 counts na nv req qa qv run
    [ ! -e "$EARTHCHEM_BLOCK_MARKER" ] || return 1
    [ -s "$EARTHCHEM_RUN_DIR/run_id" ] || die "no run in progress"
    run="$(cat "$EARTHCHEM_RUN_DIR/run_id")"
    out="$EARTHCHEM_RUN_DIR/shards/$p"
    rm -rf "$out"
    counts="$(earthchem_fetch shard "$p" "$out")" || rc=$?
    if [ "$rc" = 2 ]; then
        touch "$EARTHCHEM_BLOCK_MARKER"
        warn "shard $p: the API refused the request; stopping"
        return 1
    elif [ "$rc" != 0 ]; then
        warn "shard $p: could not be read"
        return 1
    fi
    read -r na nv req <<<"$counts"
    qa="earthchem-$run-$p-a"; qv="earthchem-$run-$p-v"
    # Before as well as after: an earlier attempt at this shard in this run may have inserted and
    # then died before writing its ledger file.
    drop_parts_of "$EARTHCHEM_A_STAGE" "$qa"
    drop_parts_of "$EARTHCHEM_V_STAGE" "$qv"
    if ! { earthchem_insert "$EARTHCHEM_A_STAGE" "$out/analyses.jsonl" "$qa" \
           && earthchem_insert "$EARTHCHEM_V_STAGE" "$out/values.jsonl" "$qv"; }; then
        drop_parts_of "$EARTHCHEM_A_STAGE" "$qa"
        drop_parts_of "$EARTHCHEM_V_STAGE" "$qv"
        warn "shard $p: the insert failed"
        return 1
    fi
    local wa wv
    wa=0; wv=0
    [ "$na" = 0 ] || wa="$(inserted_rows "$qa")"
    [ "$nv" = 0 ] || wv="$(inserted_rows "$qv")"
    if [ "$wa" != "$na" ] || [ "$wv" != "$nv" ]; then
        drop_parts_of "$EARTHCHEM_A_STAGE" "$qa"
        drop_parts_of "$EARTHCHEM_V_STAGE" "$qv"
        warn "shard $p: read $na analyses and $nv values but the inserts wrote $wa and $wv"
        return 1
    fi
    printf '%s\t%s\t%s\t%s\n' "$p" "$na" "$nv" "$req" > "$EARTHCHEM_RUN_DIR/done/$p"
    rm -rf "$out"
    log "shard $p: $na analyses, $nv values, $req request(s)"
}

# earthchem_insert <table> <jsonl> <query id>
# Unknown fields are an error, not skipped: a key fetch.py writes that the table does not have
# would otherwise vanish in silence (the Native-by-name trap of the loader notes, in JSON form).
earthchem_insert() {
    local t="$1" f="$2" q="$3"
    [ -s "$f" ] || return 0
    ch --query_id "$q" --input_format_skip_unknown_fields 0 \
       --query "INSERT INTO \`$DB\`.\`$t\` FORMAT JSONEachRow" < "$f"
}

# earthchem_reload - the whole load: resume or start a run, read every shard, check, swap.
earthchem_reload() {
    local source_count shards todo=() p
    source_count="$(earthchem_fetch count)" || die "the API would not give its count"
    [ "$source_count" -gt 100000 ] || die "the API counts only $source_count analyses; refusing to reload from it"

    if [ -s "$EARTHCHEM_RUN_DIR/run_id" ] && table_exists "$EARTHCHEM_A_STAGE" && table_exists "$EARTHCHEM_V_STAGE"; then
        log "resuming run $(cat "$EARTHCHEM_RUN_DIR/run_id"): $(find "$EARTHCHEM_RUN_DIR/done" -type f | wc -l) shard(s) already staged"
    else
        rm -rf "$EARTHCHEM_RUN_DIR"
        mkdir -p "$EARTHCHEM_RUN_DIR/done" "$EARTHCHEM_RUN_DIR/shards"
        create_staging earthchem_analyses "$EARTHCHEM_A_STAGE" >/dev/null
        create_staging earthchem_values "$EARTHCHEM_V_STAGE" >/dev/null
        date -u +%Y%m%d%H%M%S > "$EARTHCHEM_RUN_DIR/run_id"
        log "new run $(cat "$EARTHCHEM_RUN_DIR/run_id"); the API counts about $source_count analyses"
    fi
    rm -f "$EARTHCHEM_BLOCK_MARKER"

    if [ -n "${EARTHCHEM_SHARDS:-}" ]; then
        shards="$(tr ' ,' '\n\n' <<<"$EARTHCHEM_SHARDS" | sed '/^$/d')"
    else
        shards="$(earthchem_all_shards)"
    fi
    for p in $shards; do [ -e "$EARTHCHEM_RUN_DIR/done/$p" ] || todo+=("$p"); done
    log "${#todo[@]} shard(s) to read, $EARTHCHEM_JOBS at a time"
    local ok=1
    if [ "${#todo[@]}" -gt 0 ]; then
        printf '%s\n' "${todo[@]}" \
            | DATASETS_NO_LOCK=1 xargs -P "$EARTHCHEM_JOBS" -L1 "$DATASET_DIR/populate/run.sh" --unit || ok=0
    fi
    [ ! -e "$EARTHCHEM_BLOCK_MARKER" ] || die "stopped: the API refused us; the next run resumes from the staged shards"
    [ "$ok" = 1 ] || die "at least one shard failed; the next run resumes from the staged shards"

    earthchem_swap "$source_count"
}

# earthchem_swap <source count> - checks the staged run against its ledger and the API, then swaps.
earthchem_swap() {
    local source_count="$1" n na nv req sa sv dup prev
    n="$(find "$EARTHCHEM_RUN_DIR/done" -type f | wc -l)"
    if [ "$n" -ne 256 ]; then
        log "$n of 256 shards staged; not swapping (a narrowed run stops here)"
        return 0
    fi
    read -r na nv req < <(cat "$EARTHCHEM_RUN_DIR"/done/* | awk -F'\t' '{a+=$2; v+=$3; r+=$4} END {print a+0, v+0, r+0}')
    sa="$(table_rows "$EARTHCHEM_A_STAGE")"; sv="$(table_rows "$EARTHCHEM_V_STAGE")"
    [ "$sa" = "$na" ] && [ "$sv" = "$nv" ] \
        || die "staging holds $sa analyses and $sv values, the ledger says $na and $nv; not swapping"
    dup="$(ch_query "SELECT count() - uniqExact(batch_id) FROM \`$DB\`.\`$EARTHCHEM_A_STAGE\`")"
    [ "$dup" = 0 ] || die "$dup duplicate batch ids in staging; not swapping"
    # The API's count is an estimate that has been seen 2.7% off in either direction; the crawl
    # read 756,000 against 752,534 on 2026-11-29. Five percent short means shards came back
    # truncated, not that the estimate wobbled.
    [ "$na" -ge $((source_count * 95 / 100)) ] \
        || die "read $na analyses against the API's estimate of $source_count; not swapping"
    # And never a big step down from the last load: PetDB grows, and a tenth gone overnight is a
    # broken source, not a curated one.
    prev="$(ch_query "SELECT analyses FROM \`$DB\`.earthchem_loads ORDER BY loaded_at DESC LIMIT 1")"
    if [ -n "$prev" ] && [ "$na" -lt $((prev * 90 / 100)) ] && [ "${EARTHCHEM_ALLOW_SHRINK:-0}" != 1 ]; then
        die "read $na analyses, the last load had $prev; set EARTHCHEM_ALLOW_SHRINK=1 if that is real"
    fi
    replace_from_staging earthchem_analyses "$EARTHCHEM_A_STAGE"
    replace_from_staging earthchem_values "$EARTHCHEM_V_STAGE"
    ch_query "INSERT INTO \`$DB\`.earthchem_loads (loaded_at, source_count, analyses, value_rows, shards, requests)
              VALUES (now(), $source_count, $na, $nv, $n, $req)"
    rm -rf "$EARTHCHEM_RUN_DIR"
    log "done: $na analyses and $nv values swapped in ($req requests)"
}
