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

################################################################################
# Ways, relations and the road graph
################################################################################
# The same planet export carries the ways (each an ordered list of node ids) and the relations
# (ordered, typed, role-labelled members). Measured on the 2026-12-04 export: 1,237,889,029 ways
# holding 13,147,938,442 node references, 15,377,535 relations with 177,767,005 members. ORC
# filter push-down does not skip the node stripes - `type` has no useful stripe statistics - so
# each of these reads the whole 122 GiB file, about fifteen minutes on the writer.
#
# A way whose node list is empty, or a relation with no members, is kept: both exist in OSM
# (mostly broken edits) and dropping them would make the table disagree with the planet's count.
OSM_ORC_STRUCTURE="id Int64, type LowCardinality(String), tags Map(String, String), nds Array(Tuple(ref Int64)), members Array(Tuple(type String, ref Int64, role String)), changeset Int64, timestamp DateTime64(9), uid Int64, user String, version Int64"

# osm_insert_retry <table> <INSERT query> - run an insert into a staging or scratch table, starting
# over from an empty table up to OSM_INSERT_ATTEMPTS times (default 3).
#
# R2 now and then fails a part write with an S3_ERROR whose message is empty (three times on the
# writer between 2026-12-17 and 2026-12-18, across all loaders). The first ways load died that way
# twelve minutes in. Inserts here run for fifteen minutes to hours, so one such error in a run is
# likely enough to plan for. The table is truncated before each attempt, so a retry never stacks on
# the rows of the failed one, and the caller only swaps after this returns success.
osm_insert_retry() {
    local t="$1" q="$2" i
    for (( i = 1; i <= ${OSM_INSERT_ATTEMPTS:-3}; i++ )); do
        ch_query "TRUNCATE TABLE \`$DB\`.\`$t\` $DROP_LIMITS" >/dev/null || return 1
        ch_query "$q" && return 0
        warn "$t: insert attempt $i failed"
        sleep 60
    done
    return 1
}

# osm_rebuild_from_planet <table> <SELECT> - geo_rebuild with osm_insert_retry, and the same
# refusal to swap in an empty or much smaller table.
osm_rebuild_from_planet() {
    local t="$1" q="$2" s new_rows old_rows
    s="$(create_staging "$t")"
    osm_insert_retry "$s" "INSERT INTO \`$DB\`.\`$s\` $q" || die "$t: load failed; the live table is untouched"
    new_rows="$(table_rows "$s")"; old_rows="$(table_rows "$t")"
    log "$t: $new_rows rows loaded into staging ($old_rows live)"
    if [ "${GEO_ALLOW_SHRINK:-0}" != 1 ] && { [ "$new_rows" -eq 0 ] || [ "$new_rows" -lt $((old_rows / 2)) ]; }; then
        die "$t: staging has $new_rows rows against $old_rows live; not swapping (inspect $s; GEO_ALLOW_SHRINK=1 overrides)"
    fi
    replace_from_staging "$t" "$s"
}

osm_rebuild_ways() {
    osm_rebuild_from_planet osm_ways "
        SELECT toUInt64(id) AS id, arrayMap(n -> toUInt64(n.ref), nds) AS nodes, toDateTime(timestamp) AS timestamp,
               toUInt64(greatest(changeset, 0)) AS changeset, toUInt32(greatest(uid, 0)) AS uid, user,
               toUInt32(greatest(version, 0)) AS version, tags
        FROM s3('$OSM_PLANET', NOSIGN, 'ORC', '$OSM_ORC_STRUCTURE')
        WHERE type = 'way'
        SETTINGS $GEO_LOAD_SETTINGS, input_format_orc_filter_push_down = 1"
}

osm_rebuild_relations() {
    osm_rebuild_from_planet osm_relations "
        SELECT toUInt64(id) AS id,
               arrayMap(m -> (m.type, toUInt64(m.ref), m.role), members)::Array(Tuple(type LowCardinality(String), ref UInt64, role LowCardinality(String))) AS members,
               toDateTime(timestamp) AS timestamp, toUInt64(greatest(changeset, 0)) AS changeset,
               toUInt32(greatest(uid, 0)) AS uid, user, toUInt32(greatest(version, 0)) AS version, tags
        FROM s3('$OSM_PLANET', NOSIGN, 'ORC', '$OSM_ORC_STRUCTURE')
        WHERE type = 'relation'
        SETTINGS $GEO_LOAD_SETTINGS, input_format_orc_filter_push_down = 1"
}

# osm_rebuild_road_edges - derive the road graph from osm_ways and osm_nodes, as they are now.
#
# Two steps through a local scratch table, because the naive one-step form does not fit:
#
# 1. Every node reference of every highway way is looked up in osm_nodes. osm_nodes is sorted
#    spatially, not by id, so this is a hash join, and the build side is far too big for memory:
#    2,967,162,352 references from 271,254,982 highway ways (2026-12-21), over 100 GiB as a hash
#    table. grace_hash was tried and fails in its final phase, where a bucket it can no longer
#    split exceeds any cap set to protect the shared writer (12.11 GiB against 8, every attempt).
#    So the split is done here instead: OSM_EDGE_PASSES passes (24) by node id modulo, each a
#    plain hash join of about an eighth of a billion references against one scan of osm_nodes
#    (3.5 minutes on the writer). The result goes to a scratch table on the local disk, sorted
#    by (way_id, seq).
# 2. Reading that back in order, each way's points are reassembled and paired off. The ordering
#    makes the aggregation streaming rather than one huge hash table.
#
# A reference whose node is not in osm_nodes - outside the Mercator limit, or an inconsistency
# the planet itself has - drops out in the join. Pairing by position would then draw a segment
# straight across the gap, so a segment is only emitted between references whose positions in the
# way are adjacent (`seq` differs by one). The way is split there instead.
osm_rebuild_road_edges() {
    local pts=osm_road_points_scratch s
    ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$pts\` $DROP_LIMITS"
    ch_query "CREATE TABLE \`$DB\`.\`$pts\`
        (way_id UInt64, seq UInt32, node UInt64, lat Float64, lon Float64,
         highway LowCardinality(String), oneway LowCardinality(String), junction LowCardinality(String),
         maxspeed LowCardinality(String), access LowCardinality(String), name String)
        ENGINE = MergeTree ORDER BY (way_id, seq)" || return 1
    ch_query "TRUNCATE TABLE \`$DB\`.\`$pts\`" >/dev/null || return 1
    local k i n="${OSM_EDGE_PASSES:-24}" ok
    for (( k = 0; k < n; k++ )); do
        ok=0
        for (( i = 1; i <= ${OSM_INSERT_ATTEMPTS:-3}; i++ )); do
            # A failed attempt may have left part of this pass behind; only this pass is removed.
            [ "$i" = 1 ] || ch_query "DELETE FROM \`$DB\`.\`$pts\` WHERE node % $n = $k" >/dev/null || return 1
            if ch_query "INSERT INTO \`$DB\`.\`$pts\`
                SELECT r.way_id, r.seq, r.node, n.lat, n.lon, r.highway, r.oneway, r.junction, r.maxspeed, r.access, r.name
                FROM (SELECT id, lat, lon FROM \`$DB\`.osm_nodes WHERE id % $n = $k) AS n
                INNER JOIN (
                    SELECT id AS way_id, toUInt32(s) AS seq, node, highway, oneway, junction, maxspeed, access, name
                    FROM \`$DB\`.osm_ways ARRAY JOIN nodes AS node, arrayEnumerate(nodes) AS s
                    WHERE highway != '' AND node % $n = $k
                ) AS r ON n.id = r.node
                SETTINGS join_algorithm = 'hash', max_memory_usage = ${OSM_EDGE_MEMORY:-42949672960},
                         max_insert_threads = 16, max_threads = 32"; then
                ok=1; break
            fi
            warn "osm_road_edges: pass $((k + 1))/$n attempt $i failed"; sleep 60
        done
        [ "$ok" = 1 ] || return 1
        log "osm_road_edges: pass $((k + 1))/$n done"
    done
    log "osm_road_edges: $(table_rows "$pts") road points located"

    s="$(create_staging osm_road_edges)"
    osm_insert_retry "$s" "$(osm_pair_points_sql "$pts" "$s")" || return 1
    replace_from_staging osm_road_edges "$s"
    ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$pts\` $DROP_LIMITS"
    # Everything marked so far is in the graph just built.
    osm_road_dirty_clear
    state_set road_points_ready 0
    state_set road_edges_built "$(date -u +%FT%TZ)"
}

# osm_pair_points_sql <points table> <target table> - the INSERT that turns located road points
# (way_id, seq, node, lat, lon and the way's tags) into segments.
#
# Every alias differs from the column it reads (the alias-shadowing trap), and the pairing sits
# in its own subquery so its WHERE sees the tuples rather than the aggregate. Points sorted by
# (way_id, seq) make the aggregation stream; it is still correct, only slower, when they are not.
osm_pair_points_sql() {
    local pts="$1" target="$2"
    cat <<SQL
INSERT INTO \`$DB\`.\`$target\`
    (way_id, seq, from_node, to_node, from_lat, from_lon, to_lat, to_lon, length_m,
     highway, oneway, junction, maxspeed, access, name)
SELECT way_id, p.1, p.2, q.2, p.3, p.4, q.3, q.4, geoDistance(p.4, p.3, q.4, q.3),
       hw, ow, jn, ms, ac, nm
FROM (
    SELECT way_id, arraySort(groupArray((seq, node, lat, lon))) AS pts,
           any(highway) AS hw, any(oneway) AS ow, any(junction) AS jn,
           any(maxspeed) AS ms, any(access) AS ac, any(name) AS nm
    FROM \`$DB\`.\`$pts\` GROUP BY way_id
)
ARRAY JOIN arrayPopBack(pts) AS p, arrayPopFront(pts) AS q
WHERE q.1 = p.1 + 1
SETTINGS optimize_aggregation_in_order = 1, max_memory_usage = ${OSM_EDGE_MEMORY:-42949672960}, $GEO_LOAD_SETTINGS
SQL
}

################################################################################
# Keeping the road graph current without rebuilding it
################################################################################
# A segment depends on one way (its node list and tags) and two nodes (their positions). So after
# a day's diffs the only segments that can be wrong are those of ways the diffs changed or deleted,
# and of ways passing through a node the diffs changed or deleted. Each diff batch records those
# ways and nodes - with their new node lists, tags and positions, straight from the diff - in
# osm_road_dirty_ways and osm_road_dirty_nodes, and osm_update_road_edges redoes exactly those ways.
#
# It avoids reading osm_ways and osm_nodes, which is the point: their node lists and coordinates
# are 22 and 133 GiB on R2 and read at under 100 MB/s, so the first, straightforward version spent
# 201 of its 217 minutes there for 364,115 ways (2026-12-21). Instead:
#   - a changed way's node list and tags come from its mark;
#   - an unchanged way through a moved node gets its node list back from its own segments;
#   - a position comes from the node's mark if it moved, else from the existing segments;
#   - only a node that is on no road and did not change - a road newly attached to, say, a building
#     corner - is looked up in osm_nodes, as one small IN set.
# The existing segments are current for every node without a mark, because every earlier change
# was applied the same way.
#
# A gap in an unchanged way (a node osm_nodes did not have) is kept as it is. If that very node is
# created later, the way is not redone until the way itself changes or a full rebuild runs.
#
# The marks stay until the update succeeds, so a failed or skipped update is redone next run. The
# points of the affected ways are built before any segment is deleted, and kept in a scratch table
# until they are inserted: a run that dies after the delete finishes from that table, because the
# segments it would otherwise rebuild them from are gone. These tables are writer-side scratch on the
# local disk and are never published.
osm_road_dirty_tables() {
    ch_query "CREATE TABLE IF NOT EXISTS \`$DB\`.osm_road_dirty_nodes
        (id UInt64, version UInt32, present UInt8, lat Float64, lon Float64)
        ENGINE = MergeTree ORDER BY id" >/dev/null || return 1
    ch_query "CREATE TABLE IF NOT EXISTS \`$DB\`.osm_road_dirty_ways
        (id UInt64, version UInt32, present UInt8, nodes Array(UInt64),
         highway LowCardinality(String), oneway LowCardinality(String), junction LowCardinality(String),
         maxspeed LowCardinality(String), access LowCardinality(String), name String)
        ENGINE = MergeTree ORDER BY id" >/dev/null
}

osm_road_dirty_clear() {
    osm_road_dirty_tables || return 1
    ch_query "TRUNCATE TABLE \`$DB\`.osm_road_dirty_nodes" >/dev/null &&
    ch_query "TRUNCATE TABLE \`$DB\`.osm_road_dirty_ways" >/dev/null
}

# osm_mark_road_nodes <reduced node diff table> - `present` follows the filter osm_nodes applies, so
# a node that left the table (deleted, or beyond the Mercator limit) is missing here too.
osm_mark_road_nodes() {
    osm_road_dirty_tables || return 1
    ch_query "INSERT INTO \`$DB\`.osm_road_dirty_nodes
        SELECT id, version,
               action != 'delete' AND lat IS NOT NULL AND lon IS NOT NULL AND lat > -85.0511 AND lat < 85.0511,
               ifNull(lat, 0), ifNull(lon, 0)
        FROM \`$DB\`.\`$1\`"
}

# osm_mark_road_ways <reduced way diff table>
osm_mark_road_ways() {
    osm_road_dirty_tables || return 1
    ch_query "INSERT INTO \`$DB\`.osm_road_dirty_ways
        SELECT id, version, action != 'delete', nodes, tags['highway'], tags['oneway'], tags['junction'],
               tags['maxspeed'], tags['access'], tags['name']
        FROM \`$DB\`.\`$1\`"
}

osm_update_road_edges() {
    local pts=osm_road_points_scratch aff=osm_road_affected_scratch pos=osm_road_positions_scratch
    local nodes ways missing
    osm_road_dirty_tables || return 1

    # A run that died between the delete and the insert: finish it from its saved points first. Its
    # marks were kept, so the normal pass below then redoes those ways once more, harmlessly.
    if [ "$(state_get road_points_ready)" = 1 ] && table_exists "$pts"; then
        log "osm_road_edges: finishing an interrupted update from its saved points"
        ch_query "DELETE FROM \`$DB\`.osm_road_edges WHERE way_id IN (SELECT DISTINCT way_id FROM \`$DB\`.\`$aff\`)" || return 1
        ch_query "$(osm_pair_points_sql "$pts" osm_road_edges)" || return 1
    fi
    state_set road_points_ready 0

    nodes="$(ch_query "SELECT count() FROM \`$DB\`.osm_road_dirty_nodes")"
    ways="$(ch_query "SELECT count() FROM \`$DB\`.osm_road_dirty_ways")"
    if [ "${nodes:-0}" = 0 ] && [ "${ways:-0}" = 0 ]; then log "osm_road_edges: nothing changed"; return 0; fi

    # The latest mark per id: several batches since the last update may each have changed it.
    local dn="(SELECT id, argMax(present, version) AS present, argMax(lat, version) AS lat, argMax(lon, version) AS lon
               FROM \`$DB\`.osm_road_dirty_nodes GROUP BY id)"
    local dw="(SELECT id, argMax(present, version) AS present, argMax(nodes, version) AS nodes,
                      argMax(highway, version) AS highway, argMax(oneway, version) AS oneway,
                      argMax(junction, version) AS junction, argMax(maxspeed, version) AS maxspeed,
                      argMax(access, version) AS access, argMax(name, version) AS name
               FROM \`$DB\`.osm_road_dirty_ways GROUP BY id)"

    # One scan of the segments' node columns finds every segment touching a node of interest: a
    # marked node, or any node of a changed way. Coordinates are read only for the granules that
    # match. Scans of osm_road_edges are the cost of this whole update - each took 17 to 51 minutes
    # on the loaded writer (2026-12-21) - so everything else below reads this small result instead.
    local hits=osm_road_hits_scratch
    ch_query "DROP TABLE IF EXISTS \`$DB\`.osm_road_wanted_scratch $DROP_LIMITS" >/dev/null
    ch_query "CREATE TABLE \`$DB\`.osm_road_wanted_scratch ENGINE = MergeTree ORDER BY id AS
        SELECT DISTINCT id FROM (
            SELECT id FROM \`$DB\`.osm_road_dirty_nodes
            UNION ALL
            SELECT arrayJoin(nodes) AS id FROM \`$DB\`.osm_road_dirty_ways WHERE present AND highway != ''
        )" || return 1
    ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$hits\` $DROP_LIMITS" >/dev/null
    ch_query "CREATE TABLE \`$DB\`.\`$hits\` ENGINE = MergeTree ORDER BY way_id AS
        SELECT way_id, from_node, to_node, from_lat, from_lon, to_lat, to_lon FROM \`$DB\`.osm_road_edges
        WHERE from_node IN (SELECT id FROM \`$DB\`.osm_road_wanted_scratch)
           OR to_node IN (SELECT id FROM \`$DB\`.osm_road_wanted_scratch)" || return 1

    # The affected ways: changed (their node lists come from the marks), or unchanged but through a
    # moved node (their node lists come from their own segments).
    ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$aff\` $DROP_LIMITS" >/dev/null
    ch_query "CREATE TABLE \`$DB\`.\`$aff\` ENGINE = MergeTree ORDER BY way_id AS
        SELECT way_id, max(changed) AS changed FROM (
            SELECT id AS way_id, 1 AS changed FROM \`$DB\`.osm_road_dirty_ways
            UNION ALL
            SELECT way_id, 0 AS changed FROM \`$DB\`.\`$hits\`
            WHERE from_node IN (SELECT id FROM \`$DB\`.osm_road_dirty_nodes)
               OR to_node IN (SELECT id FROM \`$DB\`.osm_road_dirty_nodes)
        ) GROUP BY way_id" || return 1

    # Every point of every affected way that is still a road: the changed ways from their marks,
    # the others from their segments - the one other read of osm_road_edges, by way_id, and it
    # brings their coordinates along (each segment gives its start, and the last one its end too).
    ch_query "DROP TABLE IF EXISTS \`$DB\`.osm_road_refs_scratch $DROP_LIMITS" >/dev/null
    ch_query "CREATE TABLE \`$DB\`.osm_road_refs_scratch ENGINE = MergeTree ORDER BY (way_id, seq) AS
        SELECT id AS way_id, toUInt32(s) AS seq, node, nan AS la, nan AS lo, highway, oneway, junction, maxspeed, access, name
        FROM $dw ARRAY JOIN nodes AS node, arrayEnumerate(nodes) AS s
        WHERE present AND highway != ''
        UNION ALL
        SELECT DISTINCT way_id, toUInt32(sq) AS seq, nd AS node, pla AS la, plo AS lo, highway, oneway, junction, maxspeed, access, name
        FROM (
            SELECT way_id, arrayJoin([(seq, from_node, from_lat, from_lon), (seq + 1, to_node, to_lat, to_lon)]) AS t,
                   t.1 AS sq, t.2 AS nd, t.3 AS pla, t.4 AS plo, highway, oneway, junction, maxspeed, access, name
            FROM \`$DB\`.osm_road_edges
            WHERE way_id IN (SELECT way_id FROM \`$DB\`.\`$aff\` WHERE changed = 0)
        )" || return 1

    # Positions: a marked node's mark wins (a node marked as gone gets no position, so its point
    # drops out); then the coordinates already on segments; then, for whatever is left, osm_nodes.
    ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$pos\` $DROP_LIMITS" >/dev/null
    ch_query "CREATE TABLE \`$DB\`.\`$pos\` (id UInt64, present UInt8, lat Float64, lon Float64)
        ENGINE = MergeTree ORDER BY id" || return 1
    ch_query "INSERT INTO \`$DB\`.\`$pos\` SELECT id, present, lat, lon FROM $dn
        WHERE id IN (SELECT node FROM \`$DB\`.osm_road_refs_scratch)" || return 1
    ch_query "INSERT INTO \`$DB\`.\`$pos\`
        SELECT nd, 1, any(pla), any(plo) FROM (
            SELECT node AS nd, la AS pla, lo AS plo FROM \`$DB\`.osm_road_refs_scratch WHERE NOT isNaN(la)
            UNION ALL
            SELECT t.1, t.2, t.3 FROM (
                SELECT arrayJoin([(from_node, from_lat, from_lon), (to_node, to_lat, to_lon)]) AS t FROM \`$DB\`.\`$hits\`)
        )
        WHERE nd IN (SELECT node FROM \`$DB\`.osm_road_refs_scratch) AND nd NOT IN (SELECT id FROM \`$DB\`.\`$pos\`)
        GROUP BY nd" || return 1
    missing="$(ch_query "SELECT count() FROM (SELECT DISTINCT node FROM \`$DB\`.osm_road_refs_scratch WHERE node NOT IN (SELECT id FROM \`$DB\`.\`$pos\`))")"
    if [ "${missing:-0}" -gt 0 ]; then
        ch_query "INSERT INTO \`$DB\`.\`$pos\` SELECT id, 1, lat, lon FROM \`$DB\`.osm_nodes
            WHERE id IN (SELECT node FROM \`$DB\`.osm_road_refs_scratch WHERE node NOT IN (SELECT id FROM \`$DB\`.\`$pos\`))" || return 1
    fi

    ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$pts\` $DROP_LIMITS" >/dev/null
    ch_query "CREATE TABLE \`$DB\`.\`$pts\`
        (way_id UInt64, seq UInt32, node UInt64, lat Float64, lon Float64,
         highway LowCardinality(String), oneway LowCardinality(String), junction LowCardinality(String),
         maxspeed LowCardinality(String), access LowCardinality(String), name String)
        ENGINE = MergeTree ORDER BY (way_id, seq)" || return 1
    ch_query "INSERT INTO \`$DB\`.\`$pts\`
        SELECT r.way_id, r.seq, r.node, p.lat, p.lon, r.highway, r.oneway, r.junction, r.maxspeed, r.access, r.name
        FROM \`$DB\`.osm_road_refs_scratch AS r
        INNER JOIN (SELECT id, lat, lon FROM \`$DB\`.\`$pos\` WHERE present) AS p ON p.id = r.node" || return 1
    state_set road_points_ready 1

    ch_query "DELETE FROM \`$DB\`.osm_road_edges WHERE way_id IN (SELECT way_id FROM \`$DB\`.\`$aff\`)" || return 1
    ch_query "$(osm_pair_points_sql "$pts" osm_road_edges)" || return 1
    state_set road_points_ready 0

    log "osm_road_edges: $nodes node and $ways way marks touched $(table_rows "$aff") ways; $(table_rows "$pts") points ($missing read from osm_nodes)"
    local t
    for t in "$pts" "$aff" "$pos" "$hits" osm_road_refs_scratch osm_road_wanted_scratch; do
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$t\` $DROP_LIMITS" >/dev/null
    done
    osm_road_dirty_clear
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
    local first="$1" last="$2" seq ts f stage hist_wm node_wm ways_wm rel_wm changed any=0 stamps=()
    local pending="$STATE_DIR/pending_watermarks"
    stage="osm_diff_staging"
    ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$stage\` $DROP_LIMITS" >/dev/null
    ch_query "CREATE TABLE \`$DB\`.\`$stage\`
        (sequence UInt64, action LowCardinality(String), id UInt64,
         lat Nullable(Float64), lon Nullable(Float64),
         timestamp DateTime, changeset UInt64, uid UInt32, user String, version UInt32,
         tags Map(LowCardinality(String), String))
        ENGINE = MergeTree ORDER BY id" >/dev/null || return 1
    osm_diff_element_staging || return 1

    # The watermarks of a batch are fixed when it first starts and saved, and a rerun of the same
    # batch reuses them. Recomputing them is wrong after a partial failure: an insert that died
    # halfway (the writer restarted under the history insert on 2026-12-20) has already raised
    # max(timestamp), and the rerun would skip the rest of the batch for good. With the saved
    # watermark the rerun first removes the partial history rows and then inserts all of them. The
    # other tables need no clean-up - they are cleared of the changed ids before each insert.
    if [ -f "$pending" ] && [ "$(cut -f1 "$pending")" = "$first" ]; then
        IFS=$'\t' read -r _ hist_wm node_wm ways_wm rel_wm <"$pending"
        log "batch from $first was interrupted before; redoing it from its saved watermarks"
        ch_query "DELETE FROM \`$DB\`.osm_nodes_history WHERE timestamp > '$hist_wm'" \
            || { warn "could not remove the interrupted batch's history rows"; return 1; }
    else
        hist_wm="$(osm_max_timestamp osm_nodes_history)"
        node_wm="$(osm_max_timestamp osm_nodes)"
        ways_wm="$(osm_max_timestamp osm_ways)"
        rel_wm="$(osm_max_timestamp osm_relations)"
        [ -n "$hist_wm" ] && [ -n "$node_wm" ] && [ -n "$ways_wm" ] && [ -n "$rel_wm" ] \
            || { warn "could not read the watermarks"; return 1; }
        printf '%s\t%s\t%s\t%s\t%s\n' "$first" "$hist_wm" "$node_wm" "$ways_wm" "$rel_wm" >"$pending.tmp" && mv "$pending.tmp" "$pending"
    fi
    # An empty answer is a failed query (the writer's shared memory limit killed this one on
    # 2026-12-19), not an empty table - both tables are checked non-empty before this runs. Going
    # on would compare every timestamp with '' and fail later, less clearly.

    for (( seq = first; seq <= last; seq++ )); do
        ts="$(osm_seq_timestamp "$seq")"
        [ -n "$ts" ] || { [ "$any" = 1 ] && break; warn "sequence $seq has no state file yet"; return 2; }
        f="$WORK_DIR/diff-$seq.osc.gz"
        fetch "$OSM_REPLICATION/$(osm_seq_path "$seq").osc.gz" "$f" || return 1
        # The sequence is not in the file, so it is supplied here through input().
        python3 -I "$DATASET_DIR/parse_osc.py" --ways "$f.ways" --relations "$f.relations" "$f" 2>/dev/null |
            ch --query "INSERT INTO \`$DB\`.\`$stage\`
                        SELECT $seq, action, id, lat, lon, timestamp, changeset, uid, user, version, tags
                        FROM input('action String, id UInt64, lat Nullable(Float64), lon Nullable(Float64),
                                    timestamp DateTime, changeset UInt64, uid UInt32, user String,
                                    version UInt32, tags Map(LowCardinality(String), String)')
                        FORMAT JSONEachRow" --date_time_input_format best_effort \
            || { warn "sequence $seq: parsing or insert failed"; return 1; }
        osm_stage_elements "$seq" "$f" || { warn "sequence $seq: way or relation insert failed"; return 1; }
        rm -f "$f" "$f.ways" "$f.relations"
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
        osm_mark_road_nodes osm_diff_latest || { warn "batch $first-$OSM_LAST_IN_BATCH: marking road nodes failed"; return 1; }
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

    # Ways and relations before the ledger, so a batch that dies here is redone whole. Redoing is
    # harmless: each table is cleared of the changed ids and given their latest version again.
    osm_apply_elements osm_ways "$first-$OSM_LAST_IN_BATCH" "$ways_wm" || return 1
    osm_apply_elements osm_relations "$first-$OSM_LAST_IN_BATCH" "$rel_wm" || return 1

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
    rm -f "$pending"
    ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$stage\` $DROP_LIMITS" >/dev/null
    ch_query "DROP TABLE IF EXISTS \`$DB\`.osm_diff_latest $DROP_LIMITS" >/dev/null
    ch_query "DROP TABLE IF EXISTS \`$DB\`.osm_diff_ways_staging $DROP_LIMITS" >/dev/null
    ch_query "DROP TABLE IF EXISTS \`$DB\`.osm_diff_relations_staging $DROP_LIMITS" >/dev/null
    log "sequences $first-$OSM_LAST_IN_BATCH: $changed nodes changed"
}

# Ways and relations from the same diffs. Staged per batch next to the nodes, then folded into
# osm_ways and osm_relations the way osm_nodes is: the latest version of each changed id within the
# batch replaces whatever the table had, and a deletion just removes it. Both tables are sorted by
# id, so unlike osm_nodes the removal is a primary-key lookup rather than a scan.
#
# The watermark is each table's own max(timestamp), taken when the batch starts, because the ways and relations come from a
# newer planet export than the nodes' starting point: diffs the export already contains are skipped
# for these tables while still being applied to the nodes.
osm_diff_element_staging() {
    local t
    for t in osm_diff_ways_staging osm_diff_relations_staging; do
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$t\` $DROP_LIMITS" >/dev/null
    done
    ch_query "CREATE TABLE \`$DB\`.osm_diff_ways_staging
        (sequence UInt64, action LowCardinality(String), id UInt64, nodes Array(UInt64),
         timestamp DateTime, changeset UInt64, uid UInt32, user String, version UInt32,
         tags Map(LowCardinality(String), String))
        ENGINE = MergeTree ORDER BY id" >/dev/null || return 1
    ch_query "CREATE TABLE \`$DB\`.osm_diff_relations_staging
        (sequence UInt64, action LowCardinality(String), id UInt64,
         members Array(Tuple(type LowCardinality(String), ref UInt64, role LowCardinality(String))),
         timestamp DateTime, changeset UInt64, uid UInt32, user String, version UInt32,
         tags Map(LowCardinality(String), String))
        ENGINE = MergeTree ORDER BY id" >/dev/null
}

# osm_stage_elements <sequence> <diff file> - load the .ways and .relations files parse_osc.py wrote
osm_stage_elements() {
    local seq="$1" f="$2" meta="timestamp DateTime, changeset UInt64, uid UInt32, user String, version UInt32, tags Map(LowCardinality(String), String)"
    ch --query "INSERT INTO \`$DB\`.osm_diff_ways_staging
                SELECT $seq, action, id, nodes, timestamp, changeset, uid, user, version, tags
                FROM input('action String, id UInt64, nodes Array(UInt64), $meta')
                FORMAT JSONEachRow" --date_time_input_format best_effort <"$f.ways" || return 1
    ch --query "INSERT INTO \`$DB\`.osm_diff_relations_staging
                SELECT $seq, action, id, arrayZip(member_types, member_refs, member_roles),
                       timestamp, changeset, uid, user, version, tags
                FROM input('action String, id UInt64, member_types Array(String), member_refs Array(UInt64),
                            member_roles Array(String), $meta')
                FORMAT JSONEachRow" --date_time_input_format best_effort <"$f.relations"
}

# osm_apply_elements <osm_ways|osm_relations> <batch label> <watermark saved at the batch's start>
osm_apply_elements() {
    local t="$1" label="$2" wm="$3" stage col latest changed
    case "$t" in
        osm_ways) stage=osm_diff_ways_staging; col=nodes ;;
        osm_relations) stage=osm_diff_relations_staging; col=members ;;
    esac
    # Not loaded yet: the bootstrap in update/run.sh loads the planet export, which is newer than
    # anything applied here, so there is nothing to keep in step with.
    [ -n "$(ch_query "SELECT 1 FROM \`$DB\`.\`$t\` LIMIT 1")" ] || return 0
    latest="${t}_diff_latest"
    ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$latest\` $DROP_LIMITS" >/dev/null
    # Aliases differ from the source columns for the reason osm_apply_range gives.
    ch_query "CREATE TABLE \`$DB\`.\`$latest\` ENGINE = MergeTree ORDER BY id AS
        SELECT id, a AS action, el AS $col, ts AS timestamp, cs AS changeset, ui AS uid, us AS user,
               ve AS version, tg AS tags
        FROM (
            SELECT id, argMax(action, version) AS a, argMax($col, version) AS el,
                   argMax(timestamp, version) AS ts, argMax(changeset, version) AS cs,
                   argMax(uid, version) AS ui, argMax(user, version) AS us,
                   max(version) AS ve, argMax(tags, version) AS tg
            FROM (SELECT * FROM \`$DB\`.\`$stage\` WHERE timestamp > '$wm')
            GROUP BY id
        )" >/dev/null || { warn "batch $label: could not reduce the $t diffs"; return 1; }
    changed="$(table_rows "$latest")"; changed="${changed:-0}"
    if [ "$changed" -gt 0 ]; then
        if [ "$t" = osm_ways ]; then
            osm_mark_road_ways "$latest" || { warn "batch $label: marking road ways failed"; return 1; }
        fi
        ch_query "DELETE FROM \`$DB\`.\`$t\` WHERE id IN (SELECT id FROM \`$DB\`.\`$latest\`)" \
            || { warn "batch $label: clearing $t failed"; return 1; }
        ch_query "INSERT INTO \`$DB\`.\`$t\` (id, $col, timestamp, changeset, uid, user, version, tags)
            SELECT id, $col, timestamp, changeset, uid, user, version, tags
            FROM \`$DB\`.\`$latest\` WHERE action != 'delete'" \
            || { warn "batch $label: $t insert failed"; return 1; }
    fi
    ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$latest\` $DROP_LIMITS" >/dev/null
    log "batch $label: $changed ${t#osm_} changed"
}

# osm_max_timestamp <table> - the newest element timestamp, retried.
#
# A scan of ten billion rows for one number, and on the shared writer it is refused outright when
# the server is at its memory limit (MEMORY_LIMIT_EXCEEDED twice on 2026-12-19, at 144 and 151 GiB,
# though the aggregate itself needs almost nothing). Fewer threads mean fewer read buffers, and
# the limit is a moment, not a state, so waiting it out is the fix. Empty output means it failed.
osm_max_timestamp() {
    local t="$1" i v
    for (( i = 1; i <= 10; i++ )); do
        v="$(ch_query "SELECT max(timestamp) FROM \`$DB\`.\`$t\` SETTINGS max_threads = 8" 2>/dev/null)" && [ -n "$v" ] && { echo "$v"; return 0; }
        sleep 60
    done
    return 1
}
