# Shared by populate and update: clones ClickBench, parses the result files and replaces the table.
CLICKBENCH_REPO="https://github.com/ClickHouse/ClickBench"

# Always a full reload, as upload-history.py does: old results are corrected, renamed and removed too.
# Skipped when there is no new commit, or when the new commits changed no result; CLICKBENCH_FORCE=1
# reloads anyway.
clickbench_run() {
    local clone="$WORK_DIR/clone" out="$WORK_DIR/results.jsonl" head n live hash staged
    head="$(git ls-remote "$CLICKBENCH_REPO" refs/heads/main | cut -f1)"
    [ -n "$head" ] || die "could not read the newest commit of $CLICKBENCH_REPO"
    live="$(table_rows clickbench_results)"
    if [ "${CLICKBENCH_FORCE:-0}" != 1 ] && [ "$live" -gt 0 ] && [ "$(state_get commit)" = "$head" ]; then
        log "already at $head, $live rows"
        return 0
    fi

    rm -rf "$clone"
    git clone -q --depth 1 --single-branch --branch main "$CLICKBENCH_REPO" "$clone" || die "could not clone $CLICKBENCH_REPO"
    head="$(git -C "$clone" rev-parse HEAD)"
    python3 -I "$DATASET_DIR/parse.py" "$clone" > "$out" || die "parse.py failed"
    rm -rf "$clone"

    # The rows carry the blob ids, so the same rows are the same files.
    hash="$(sha256sum < "$out" | cut -d' ' -f1)"
    if [ "${CLICKBENCH_FORCE:-0}" != 1 ] && [ "$live" -gt 0 ] && [ "$(state_get rows_sha256)" = "$hash" ]; then
        state_set commit "$head"
        log "no result changed up to $head, $live rows"
        rm -f "$out"
        return 0
    fi

    n="$(wc -l < "$out")"
    # Results do get removed. More than 5% at once is a broken clone or a new layout.
    [ "$n" -ge 50000 ] && [ $((n * 100)) -ge $((live * 95)) ] || die "only $n results in the source, $live in the table"

    staged="$(create_staging clickbench_results)"
    if ! ch_insert_file "$staged" "$out" JSONEachRow --input_format_skip_unknown_fields 0 \
        || [ "$(table_rows "$staged")" != "$n" ]; then
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$staged\` $DROP_LIMITS"
        die "the staging table does not hold exactly $n rows"
    fi
    replace_from_staging clickbench_results "$staged"
    state_set rows_sha256 "$hash"
    state_set commit "$head"
    log "clickbench_results: $(table_rows clickbench_results) rows from $head"
    rm -f "$out"
}
