# Shared by populate and monitor. The transcription itself runs on a GPU machine, see gpu/ and the README.
#
# $STATE_DIR/sources   lists of recordings (sources/fetch.py)
# $STATE_DIR/out       one <talk>.json.gz per transcribed recording, collected from the GPU machine
#
# The tables are rebuilt in full from these files each time. They are a few gigabytes, and it makes the
# files the only ledger: a talk cannot be loaded twice or half.
TALKS_SRC="$STATE_DIR/sources"
TALKS_OUT="$STATE_DIR/out"
TALKS_TABLES=(talks speech slides subtitles)

# talks_collect - copy new results from the GPU machine named by TALKS_GPU (user@address), if there is one.
talks_collect() {
    mkdir -p "$TALKS_OUT"
    [ -n "${TALKS_GPU:-}" ] || { log "TALKS_GPU is not set; using the results already here"; return 0; }
    rsync -a --ignore-existing --include='*.json.gz' --exclude='*' --timeout=60 \
        -e "ssh -i ${TALKS_GPU_KEY:-$HOME/.ssh/datasets-gpu} -o IdentitiesOnly=yes -o IdentityAgent=none -o BatchMode=yes -o ConnectTimeout=15" \
        "$TALKS_GPU:talks/out/" "$TALKS_OUT/" || die "could not collect from $TALKS_GPU"
}

talks_load() {
    local rows="$WORK_DIR/rows" n t table staged want live
    rm -rf "$rows"; mkdir -p "$rows"
    n="$(python3 -I "$DATASET_DIR/convert.py" "$TALKS_SRC/talks.jsonl" "$TALKS_OUT" "$rows")" || die "convert.py failed"
    live="$(table_rows conference_talks)"
    [ "$n" -gt 0 ] && [ "$n" -ge $((live * 99 / 100)) ] || die "$n talks to load, $live in the table"
    for t in "${TALKS_TABLES[@]}"; do
        table="conference_talks_$t"; [ "$t" != talks ] || table=conference_talks
        want="$(wc -l < "$rows/$t.jsonl")"
        staged="$(create_staging "$table")"
        if ! ch_insert_file "$staged" "$rows/$t.jsonl" JSONEachRow --input_format_skip_unknown_fields 0 \
            || [ "$(table_rows "$staged")" != "$want" ]; then
            ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$staged\` $DROP_LIMITS"
            die "$staged does not hold exactly $want rows"
        fi
        if [ "$want" = 0 ]; then ch_query "DROP TABLE \`$DB\`.\`$staged\`"; continue; fi
        replace_from_staging "$table" "$staged"
        log "$table: $want rows"
    done
    rm -rf "$rows"
}
