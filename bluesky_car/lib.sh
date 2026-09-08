# Mirroring AT Protocol repositories: see populate/car_fetch.py for the route and the reasoning.
#
# There are over 20 million repositories, so a run takes a bounded sample rather than the network.
# BLUESKY_CAR_REPOS raises it; the loader is resumable, so raising it and running again extends the
# mirror rather than redoing it.

# bluesky_car_load <records table> <repos table> <how many repositories>
bluesky_car_load() {
    local rt="$1" pt="$2" n="$3"
    cd "$WORK_DIR"
    local seen="$WORK_DIR/seen.txt" manifest="$WORK_DIR/manifest.jsonl"
    rm -f "$manifest"

    # Which repositories we already hold, so a rerun extends the mirror instead of refetching it.
    ch_query "SELECT did FROM \`$DB\`.\`$pt\`" > "$seen"
    log "$(wc -l < "$seen") repositories already mirrored"

    # Records stream straight into the writer; the manifest is small and lands afterwards, so that a
    # repository is only ever marked mirrored once its records are in.
    python3 "$DATASET_DIR/populate/car_fetch.py" \
        --repos "$n" \
        --jobs "${BLUESKY_CAR_JOBS:-16}" \
        --per-host "${BLUESKY_CAR_PER_HOST:-2}" \
        --manifest "$manifest" \
        --seen "$seen" \
        | ch --query "INSERT INTO \`$DB\`.\`$rt\` FORMAT JSONEachRow" \
             --date_time_input_format best_effort \
             --input_format_skip_unknown_fields 1

    [ -s "$manifest" ] || { log "no repositories were fetched"; return 0; }
    ch_insert_file "$pt" "$manifest" JSONEachRow \
        --date_time_input_format best_effort --input_format_skip_unknown_fields 1
    rm -f "$manifest" "$seen"
}
