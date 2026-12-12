# somafm: nine days of SomaFM playlists, 25 August - 3 September 2023.
#
# https://github.com/inktrap/somafm-json - MIT. The output of inktrap's soma-songs collector
# (https://github.com/inktrap/soma-songs), which ran every half hour or so and stopped on
# 2023-09-04: music.json (42 MB, 101,299 plays) and meta.json (39 KB, 37 channels).
#
# Pinned to the last commit, so a load is reproducible; SOMAFM_REF overrides it. Both tables are
# replaced whole through staging tables, and a load whose row counts already match does nothing.

SOMAFM_REF="${SOMAFM_REF:-65493c773b9d5bf31adcce66335b0d81261f4e14}"
SOMAFM_BASE="${SOMAFM_BASE:-https://raw.githubusercontent.com/inktrap/somafm-json/$SOMAFM_REF}"

# somafm_load_table <table> <convert kind> <source file>
somafm_load_table() {
    local table="$1" kind="$2" src="$3" rows="$WORK_DIR/$1.jsonl" n staged
    python3 -I "$DATASET_DIR/convert.py" "$kind" "$src" > "$rows" 2> "$WORK_DIR/convert.log" \
        || die "convert.py $kind failed: $(tail -n3 "$WORK_DIR/convert.log")"
    n="$(wc -l < "$rows")"
    [ "$n" -gt 0 ] || die "convert.py $kind produced no rows"
    if [ "${SOMAFM_FORCE:-0}" != 1 ] && [ "$(table_rows "$table")" = "$n" ]; then
        log "$table already holds all $n rows; nothing to do"
        rm -f "$rows"; return 0
    fi
    log "loading $table: $n rows"
    staged="$(create_staging "$table")"
    if ! ch --input_format_skip_unknown_fields=0 --date_time_input_format=best_effort \
            --query "INSERT INTO \`$DB\`.\`$staged\` FORMAT JSONEachRow" < "$rows"; then
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$staged\`"
        die "the insert into $table failed"
    fi
    [ "$(table_rows "$staged")" = "$n" ] || {
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$staged\`"; die "the staging table of $table does not hold $n rows"; }
    replace_from_staging "$table" "$staged"
    rm -f "$rows"
    log "$table: $(table_rows "$table") rows"
}

somafm_run() {
    local f
    for f in music.json meta.json; do
        fetch "$SOMAFM_BASE/$f" "$WORK_DIR/$f" || die "could not download $f"
    done
    somafm_load_table somafm_channels channels "$WORK_DIR/meta.json"
    somafm_load_table somafm_plays plays "$WORK_DIR/music.json"
}
