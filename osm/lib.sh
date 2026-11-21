OSM_PLANET="https://osm-pds.s3.amazonaws.com/planet/planet-latest.orc"
OSM_HISTORY="https://osm-pds.s3.amazonaws.com/planet-history/history-latest.orc"
osm_rebuild_nodes() {
    geo_rebuild osm_nodes "
        SELECT toUInt64(id) AS id, toFloat64(lat) AS lat, toFloat64(lon) AS lon, toDateTime(timestamp) AS timestamp, toUInt64(greatest(changeset, 0)) AS changeset,
               toUInt32(greatest(uid, 0)) AS uid, user, toUInt32(greatest(version, 0)) AS version, tags
        FROM s3('$OSM_PLANET', NOSIGN, 'ORC', 'id Int64, type LowCardinality(String), tags Map(String, String), lat Nullable(Decimal(9,7)), lon Nullable(Decimal(10,7)), changeset Int64, timestamp DateTime64(9), uid Int64, user String, version Int64')
        WHERE type = 'node' AND lat IS NOT NULL AND lon IS NOT NULL AND lat > -85.0511 AND lat < 85.0511
        SETTINGS $GEO_LOAD_SETTINGS, input_format_orc_filter_push_down = 1" osm_nodes_sample10 osm_nodes_sample100
}
osm_rebuild_history() {
    geo_rebuild osm_nodes_history "
        SELECT toUInt64(id) AS id, toFloat64(lat) AS lat, toFloat64(lon) AS lon, toDateTime(timestamp) AS timestamp, toUInt64(greatest(changeset, 0)) AS changeset,
               toUInt32(greatest(uid, 0)) AS uid, user, toUInt32(greatest(version, 0)) AS version, visible, tags
        FROM s3('$OSM_HISTORY', NOSIGN, 'ORC', 'id Int64, type LowCardinality(String), tags Map(String, String), lat Nullable(Decimal(9,7)), lon Nullable(Decimal(10,7)), changeset Int64, timestamp DateTime64(9), uid Int64, user String, version Int64, visible Bool')
        WHERE type = 'node' AND lat IS NOT NULL AND lon IS NOT NULL AND lat > -85.0511 AND lat < 85.0511
        SETTINGS $GEO_LOAD_SETTINGS, input_format_orc_filter_push_down = 1"
}
# The weekly export's Last-Modified header tells whether there is a new planet file.
osm_source_version() { curl -fsSI "$1" | grep -i '^last-modified:' | cut -d' ' -f2- | tr -d '\r'; }

################################################################################
# Incremental updates from the replication diffs
################################################################################
# The planet exports above are full snapshots and rebuilding from them is ten billion rows of
# work. OSM also publishes the changes themselves, one numbered diff per day, and applying those
# is minutes. `osm_replication` records which have been applied; see that table for why the
# sequence number rather than a timestamp is what makes this gap-free.
#
# planet.openstreetmap.org redirects every one of these to S3, so the bucket is addressed
# directly - a few hundred redirects per catch-up is pure latency.
OSM_REPLICATION="${OSM_REPLICATION:-https://osm-planet-eu-central-1.s3.dualstack.eu-central-1.amazonaws.com/planet/replication/day}"

# The sequence number zero-padded to nine digits and split into three, which is how the files are
# laid out: 5052 becomes 000/005/052.
osm_seq_path() { printf '%09d' "$1" | sed 's#\(...\)\(...\)\(...\)#\1/\2/\3#'; }

osm_latest_seq() {
    curl -fsS --max-time 120 "$OSM_REPLICATION/state.txt" | sed -n 's/^sequenceNumber=//p' | tr -d '\r'
}

# osm_seq_timestamp <sequence> - the end of the window it covers, or empty if there is no such diff
osm_seq_timestamp() {
    curl -fsS --max-time 120 "$OSM_REPLICATION/$(osm_seq_path "$1").state.txt" 2>/dev/null |
        sed -n 's/^timestamp=//p' | tr -d '\\\r'
}

# osm_seq_after <ISO timestamp> - the first sequence whose window ends strictly after it.
#
# The diffs are daily and consecutive, so the answer is arithmetic from the newest one rather than
# a search. It is still verified against that sequence's own state file, and nudged if the
# arithmetic is off - a missed or doubled day in OSM's own publishing would shift the mapping, and
# guessing silently would mean replaying or skipping a day's edits.
osm_seq_after() {
    local want="$1" latest latest_ts guess ts i
    latest="$(osm_latest_seq)"; [ -n "$latest" ] || die "could not read the replication state"
    latest_ts="$(osm_seq_timestamp "$latest")"
    guess=$(( latest - $(sql_scalar "dateDiff('day', toDateTime('$want'), toDateTime('${latest_ts:-$want}'))") ))
    for i in $(seq 0 10); do
        ts="$(osm_seq_timestamp "$guess")"
        [ -n "$ts" ] || { guess=$(( guess + 1 )); continue; }
        if [ "$(sql_scalar "toDateTime('$ts') > toDateTime('$want')")" = 1 ]; then
            # Step back while the one before is also later than we need.
            while [ "$guess" -gt 1 ]; do
                ts="$(osm_seq_timestamp "$(( guess - 1 ))")"
                [ -n "$ts" ] && [ "$(sql_scalar "toDateTime('$ts') > toDateTime('$want')")" = 1 ] || break
                guess=$(( guess - 1 ))
            done
            echo "$guess"; return 0
        fi
        guess=$(( guess + 1 ))
    done
    die "could not locate the replication sequence covering $want"
}

# osm_apply_range <first sequence> <last sequence>
# Fetch a run of consecutive diffs, fold all of them into both tables in one pass, and record each.
#
# A batch rather than one diff at a time, and the reason is the delete. Removing the changed ids
# from `osm_nodes` reads the id column of ten billion rows, because `id` is not in the sort key -
# the table is ordered spatially so map tiles are cheap. Measured at about seven minutes for a
# single diff, nearly all of it that one scan, which would be sixteen hours for a four-month
# catch-up. Ten diffs cost the same scan once, because a node edited on five of those days only
# needs removing once.
#
# Everything is still recorded per sequence, so the ledger stays exact and a resume is still at
# single-diff granularity. If the batch dies partway nothing is recorded and the whole range is
# redone, which is why OSM_BATCH should not be enormous.
osm_apply_range() {
    local first="$1" last="$2" seq ts f stage hist_wm node_wm changed any=0 stamps=()
    stage="osm_diff_staging"
    ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$stage\` $DROP_LIMITS" >/dev/null
    ch_query "CREATE TABLE \`$DB\`.\`$stage\`
        (sequence UInt64, action LowCardinality(String), id UInt64,
         lat Nullable(Float64), lon Nullable(Float64),
         timestamp DateTime, changeset UInt64, uid UInt32, user String, version UInt32,
         tags Map(LowCardinality(String), String))
        ENGINE = MergeTree ORDER BY id" >/dev/null || return 1

    hist_wm="$(ch_query "SELECT max(timestamp) FROM \`$DB\`.osm_nodes_history")"
    node_wm="$(ch_query "SELECT max(timestamp) FROM \`$DB\`.osm_nodes")"

    for (( seq = first; seq <= last; seq++ )); do
        ts="$(osm_seq_timestamp "$seq")"
        [ -n "$ts" ] || { [ "$any" = 1 ] && break; warn "sequence $seq has no state file yet"; return 2; }
        f="$WORK_DIR/diff-$seq.osc.gz"
        fetch "$OSM_REPLICATION/$(osm_seq_path "$seq").osc.gz" "$f" || return 1
        # The sequence is not in the file, so it is supplied here through input().
        python3 -I "$DATASET_DIR/parse_osc.py" "$f" 2>/dev/null |
            ch --query "INSERT INTO \`$DB\`.\`$stage\`
                        SELECT $seq, action, id, lat, lon, timestamp, changeset, uid, user, version, tags
                        FROM input('action String, id UInt64, lat Nullable(Float64), lon Nullable(Float64),
                                    timestamp DateTime, changeset UInt64, uid UInt32, user String,
                                    version UInt32, tags Map(LowCardinality(String), String)')
                        FORMAT JSONEachRow" --date_time_input_format best_effort \
            || { warn "sequence $seq: parsing or insert failed"; return 1; }
        rm -f "$f"
        any=1
        OSM_LAST_IN_BATCH="$seq"
        stamps+=("$seq:$(sed 's/T/ /; s/Z//' <<<"$ts")")
    done
    [ "$any" = 1 ] || return 2

    # The same filter the full load applies: a node without coordinates, or beyond the Mercator
    # limit, has no place in a table sorted by a Mercator curve. Replication diffs do carry
    # coordinates on deletions, so a deletion still lands at the node's last known position.
    local keep="lat IS NOT NULL AND lon IS NOT NULL AND lat > -85.0511 AND lat < 85.0511"

    ch_query "INSERT INTO \`$DB\`.osm_nodes_history
        SELECT id, lat, lon, timestamp, changeset, uid, user, version, action != 'delete' AS visible, tags
        FROM \`$DB\`.\`$stage\` WHERE timestamp > '$hist_wm' AND $keep" \
        || { warn "batch $first-$OSM_LAST_IN_BATCH: history insert failed"; return 1; }

    # Every alias here is deliberately not the name of the column it comes from, and the filter
    # sits in a subquery. ClickHouse resolves aliases across the whole SELECT, so
    # `argMax(timestamp, version) AS timestamp` makes the WHERE refer to an aggregate, and
    # `max(version) AS version` puts an aggregate inside the other argMax calls. Both are errors
    # and neither is obvious from reading the query. The names are restored one level up.
    ch_query "DROP TABLE IF EXISTS \`$DB\`.osm_diff_latest $DROP_LIMITS" >/dev/null
    ch_query "CREATE TABLE \`$DB\`.osm_diff_latest ENGINE = MergeTree ORDER BY id AS
        SELECT id, a AS action, la AS lat, lo AS lon, ts AS timestamp, cs AS changeset,
               ui AS uid, us AS user, ve AS version, tg AS tags
        FROM (
            SELECT id,
                   argMax(action, version) AS a, argMax(lat, version) AS la, argMax(lon, version) AS lo,
                   argMax(timestamp, version) AS ts, argMax(changeset, version) AS cs,
                   argMax(uid, version) AS ui, argMax(user, version) AS us,
                   max(version) AS ve, argMax(tags, version) AS tg
            FROM (SELECT * FROM \`$DB\`.\`$stage\` WHERE timestamp > '$node_wm')
            GROUP BY id
        )" >/dev/null || { warn "batch $first-$OSM_LAST_IN_BATCH: could not reduce the diffs"; return 1; }
    changed="$(table_rows osm_diff_latest)"; changed="${changed:-0}"

    if [ "$changed" -gt 0 ]; then
        local t mod
        for t in osm_nodes osm_nodes_sample10 osm_nodes_sample100; do
            ch_query "DELETE FROM \`$DB\`.\`$t\` WHERE id IN (SELECT id FROM \`$DB\`.osm_diff_latest)" \
                || { warn "batch $first-$OSM_LAST_IN_BATCH: clearing $t failed"; return 1; }
        done
        ch_query "INSERT INTO \`$DB\`.osm_nodes
            SELECT id, lat, lon, timestamp, changeset, uid, user, version, tags
            FROM \`$DB\`.osm_diff_latest WHERE action != 'delete' AND $keep" \
            || { warn "batch $first-$OSM_LAST_IN_BATCH: osm_nodes insert failed"; return 1; }
        for t in osm_nodes_sample10 osm_nodes_sample100; do
            case "$t" in *_sample100) mod=100 ;; *) mod=10 ;; esac
            ch_query "INSERT INTO \`$DB\`.\`$t\`
                SELECT id, lat, lon, timestamp, changeset, uid, user, version, tags
                FROM \`$DB\`.osm_diff_latest WHERE action != 'delete' AND $keep AND rand() % $mod = 0" \
                || { warn "batch $first-$OSM_LAST_IN_BATCH: $t insert failed"; return 1; }
        done
    fi

    # One row per sequence, carrying that sequence's own numbers, so the ledger describes diffs
    # and not batches - the batch size is a tuning decision and should leave no trace in it. The
    # window-end timestamp comes from each diff's state file, which is not in the diff itself,
    # so it is carried from the download loop rather than derived from the rows.
    local pair
    for pair in "${stamps[@]}"; do
        ch_query "INSERT INTO \`$DB\`.osm_replication (sequence, timestamp, node_versions, history_rows, nodes_changed)
            SELECT ${pair%%:*}, '${pair#*:}', count(),
                   countIf(timestamp > '$hist_wm' AND $keep),
                   uniqExactIf(id, timestamp > '$node_wm')
            FROM \`$DB\`.\`$stage\` WHERE sequence = ${pair%%:*}" || return 1
    done
    ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$stage\` $DROP_LIMITS" >/dev/null
    ch_query "DROP TABLE IF EXISTS \`$DB\`.osm_diff_latest $DROP_LIMITS" >/dev/null
    log "sequences $first-$OSM_LAST_IN_BATCH: $changed nodes changed"
}
