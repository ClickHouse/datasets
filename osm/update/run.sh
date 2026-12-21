#!/usr/bin/env bash
# runner: machine
# cpu: 16
# memory: 64G
# disk: 50G
# mode: cron
# schedule: 30 3 * * *
# timeout: 48h
# Applies the OpenStreetMap replication diffs that have not been applied yet, to the nodes, ways
# and relations, and redoes the road segments of the ways they touched.
#
# Daily, because a diff costs one pass over the id column of a ten-billion-row table to remove the
# nodes it changes, and that pass does not get cheaper by running it every minute. A day's diff is
# about 70 MB and 2.4 million node versions.
#
# Gap-free by construction: OSM numbers the diffs consecutively, `osm_replication` records the
# ones that landed, and this walks the numbers in order from the last recorded to the newest
# published. It never jumps to "now". A run that dies partway leaves the sequence unrecorded and
# the next run picks it up, and a diff that cannot be fetched stops the walk rather than being
# stepped over - the next number is not useful without the one before it.
#
# The full planet rebuild that used to live here is still in lib.sh as osm_rebuild_nodes and
# osm_rebuild_history. It is the way to start over, not the way to keep up.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$LIB_DIR/geo.sh"; source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables
mkdir -p "$WORK_DIR"

# Existence, not a count. Once a diff has been applied, `SELECT count()` on osm_nodes can no
# longer be answered from part metadata - the lightweight deletes mean it has to read _row_exists
# across ten billion rows - and that turned into five minutes of this script doing nothing useful.
[ -n "$(ch_query "SELECT 1 FROM \`$DB\`.osm_nodes LIMIT 1")" ] || die "osm_nodes is empty; run populate first"

# Ways and relations, the first time: there is no copy of them to import, so they come straight
# from the planet export, about fifteen minutes each. The export is newer than the node diffs
# already applied, and the per-table watermark in osm_apply_elements skips what it contains.
for t in osm_ways osm_relations; do
    if [ -z "$(ch_query "SELECT 1 FROM \`$DB\`.$t LIMIT 1")" ]; then
        log "$t is empty; loading it from the planet export"
        "osm_rebuild_${t#osm_}"
    fi
done

from="$(ch_query "SELECT max(sequence) FROM \`$DB\`.osm_replication FINAL")"
if [ -z "$from" ] || [ "$from" = 0 ]; then
    # Nothing applied yet. Start at the first diff that ends after the older of the two tables -
    # they came from different exports and are at different vintages. Every diff is then filtered
    # per table, so the newer one is not given anything it already has.
    wm="$(ch_query "SELECT least(
            (SELECT max(timestamp) FROM \`$DB\`.osm_nodes),
            (SELECT max(timestamp) FROM \`$DB\`.osm_nodes_history))")"
    log "no diffs applied yet; the tables run to $wm"
    next="$(osm_seq_after "$wm")"
else
    next=$(( from + 1 ))
fi

latest="$(osm_latest_seq)"
[ -n "$latest" ] || die "could not read the replication state"
log "applying sequences $next through $latest ($(( latest - next + 1 )) diff(s))"

# Diffs are applied in batches because the cost is dominated by one scan of the id column of
# osm_nodes, and a batch pays for that scan once however many days it covers. A node edited on
# five of those days is removed once, not five times. Measured: about seven minutes for a single
# diff, nearly all of it that scan.
#
# The batch is also the unit of failure - nothing is recorded unless the whole of it lands - so it
# should not be enormous. Ten days is the default: an hour or so of work to redo at worst.
batch="${OSM_BATCH:-10}"
applied=0
while [ "$next" -le "$latest" ]; do
    to=$(( next + batch - 1 ))
    [ "$to" -le "$latest" ] || to="$latest"
    [ -z "${OSM_MAX_DIFFS:-}" ] || [ $(( applied + to - next + 1 )) -le "$OSM_MAX_DIFFS" ] || to=$(( next + OSM_MAX_DIFFS - applied - 1 ))
    rc=0; osm_apply_range "$next" "$to" || rc=$?
    if [ "$rc" = 2 ]; then
        log "sequence $next is not published yet; stopping here"
        break
    elif [ "$rc" != 0 ]; then
        die "sequences $next-$to failed; the next run resumes from $next"
    fi
    applied=$(( applied + OSM_LAST_IN_BATCH - next + 1 ))
    next=$(( OSM_LAST_IN_BATCH + 1 ))
    [ -z "${OSM_MAX_DIFFS:-}" ] || [ "$applied" -lt "$OSM_MAX_DIFFS" ] || { log "stopping after $applied diffs (OSM_MAX_DIFFS)"; break; }
done

# The road graph: built in full once (about four hours), then kept current by redoing only the
# ways the applied diffs touched (osm_update_road_edges). OSM_EDGES_FULL=1 forces a full rebuild.
built="$(state_get road_edges_built)"
if [ -z "$built" ] || [ "${OSM_EDGES_FULL:-0}" = 1 ]; then
    log "rebuilding osm_road_edges in full (last built ${built:-never})"
    osm_rebuild_road_edges || die "osm_road_edges rebuild failed; the previous version is still live"
    log "osm_road_edges: approximately $(ch_query "SELECT formatReadableQuantity(sum(rows)) FROM system.parts WHERE database = '$DB' AND active AND table = 'osm_road_edges'") segments"
else
    # Repeatable as a whole, so a query the shared writer kills at its memory limit is simply retried.
    for attempt in 1 2 3; do
        osm_update_road_edges && break
        [ "$attempt" = 3 ] && die "osm_road_edges update failed; its marks are kept and the next run redoes it"
        warn "osm_road_edges update attempt $attempt failed; retrying in five minutes"; sleep 300
    done
fi

# From part metadata rather than count(), for the same reason. It counts rows a lightweight
# delete has marked but not yet merged away, so it reads slightly high until merges catch up -
# which is fine for a log line and is not fine for a monitor, where the exact count is used.
log "done: applied $applied diff(s); approximately $(ch_query "SELECT formatReadableQuantity(sum(rows)) FROM system.parts WHERE database = '$DB' AND active AND table = 'osm_nodes'") nodes"
