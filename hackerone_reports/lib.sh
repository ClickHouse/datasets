# Shared by populate and update: clones the source, parses it and replaces the table.
H1_REPO="https://github.com/reddelexc/hackerone-reports"

# Always a full reload: the source refreshes the votes and bounties of old reports too. Skipped when
# the table was already built from the newest commit; HACKERONE_FORCE=1 reloads anyway.
hackerone_run() {
    local clone="$WORK_DIR/clone" out="$WORK_DIR/reports.jsonl" head n live staged
    rm -rf "$clone"
    git clone -q --single-branch "$H1_REPO" "$clone" || die "could not clone $H1_REPO"
    head="$(git -C "$clone" rev-parse HEAD)"
    live="$(table_rows hackerone_reports)"
    if [ "${HACKERONE_FORCE:-0}" != 1 ] && [ "$live" -gt 0 ] && [ "$(state_get commit)" = "$head" ]; then
        log "already at $head, $live rows"
        rm -rf "$clone"
        return 0
    fi

    python3 -I "$DATASET_DIR/parse.py" "$clone" > "$out" || die "parse.py failed"
    n="$(wc -l < "$out")"
    # Single reports do get withdrawn. More than 1% at once is a broken file.
    [ "$n" -ge 15000 ] && [ $((n * 100)) -ge $((live * 99)) ] || die "only $n reports in the source, $live in the table"

    staged="$(create_staging hackerone_reports)"
    if ! ch_insert_file "$staged" "$out" JSONEachRow --input_format_skip_unknown_fields 0 \
        || [ "$(table_rows "$staged")" != "$n" ]; then
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$staged\` $DROP_LIMITS"
        die "the staging table does not hold exactly $n rows"
    fi
    replace_from_staging hackerone_reports "$staged"

    # The whole repository, history included, since first_seen cannot be rebuilt without it.
    git -C "$clone" bundle create -q "$WORK_DIR/hackerone-reports.bundle" HEAD
    r2_upload "$WORK_DIR/hackerone-reports.bundle" "$(r2_raw_prefix hackerone-reports.bundle)"
    state_set commit "$head"
    log "hackerone_reports: $(table_rows hackerone_reports) rows from $head"
    rm -rf "$clone" "$out" "$WORK_DIR/hackerone-reports.bundle"
}
