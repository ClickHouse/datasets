# Mirroring AT Protocol repositories: see populate/car_fetch.py for the route and the reasoning.
#
# The network is ~21 million repositories, so this runs as a sequence of chunks rather than one long
# process. Each chunk streams its records into the writer, then records the repositories it covered,
# so progress is durable every few minutes and an interruption costs at most one chunk. The
# enumeration keeps its place on disk, so a rerun continues rather than re-walking every host.

# bluesky_car_chunk <records table> <repos table> <chunk size>
# Returns 3 when the network is exhausted and there is nothing left to mirror.
bluesky_car_chunk() {
    local rt="$1" pt="$2" n="$3" rc=0
    local state="$STATE_DIR/enum" manifest="$WORK_DIR/manifest.jsonl"
    rm -f "$manifest"

    set +e
    python3 "$DATASET_DIR/populate/car_fetch.py" \
        --repos "$n" \
        --jobs "${BLUESKY_CAR_JOBS:-64}" \
        --per-host "${BLUESKY_CAR_PER_HOST:-2}" \
        --manifest "$manifest" \
        --state "$state" \
        | ch --query "INSERT INTO \`$DB\`.\`$rt\` FORMAT JSONEachRow" \
             --date_time_input_format best_effort \
             --input_format_skip_unknown_fields 1
    local pipe=("${PIPESTATUS[@]}")
    set -e
    rc="${pipe[0]}"

    # The insert failing must not let the manifest claim repositories whose records were lost, so the
    # chunk is abandoned and retried by the caller - inflight.jsonl keeps its repositories queued.
    if [ "${pipe[1]}" != 0 ]; then warn "insert into $rt failed"; return 1; fi
    [ "$rc" = 0 ] || [ "$rc" = 3 ] || { warn "car_fetch.py exited $rc"; return 1; }

    # Written only now, so a repository counts as mirrored only once its records have landed.
    if [ -s "$manifest" ]; then
        ch_insert_file "$pt" "$manifest" JSONEachRow \
            --date_time_input_format best_effort --input_format_skip_unknown_fields 1
        rm -f "$manifest"
    fi
    # Only now is the chunk finished with. Until this file is gone, the next run puts its repositories
    # back on the queue, so an interruption between the records and the manifest is retried instead of
    # leaving records that nothing claims.
    rm -f "$state/inflight.jsonl"
    return "$rc"
}
