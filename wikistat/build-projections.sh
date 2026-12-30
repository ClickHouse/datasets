#!/usr/bin/env bash
# Adds the by_month and total projections of wikistat.sql to the live table and builds them in the parts
# it has. Drops by_day, which was there from 2026-12-24 to 12-29; wikistat.sql says why.
#
#   build-projections.sh [limit]    at most <limit> parts at a time (default 2)
#
# Run once, from 2026-12-24. Safe to run again: ADD is IF NOT EXISTS, and MATERIALIZE skips what a part
# already has. The hourly update goes on meanwhile: what it inserts after the ADD has the projections,
# and parts with different projections are not merged with each other, so none are lost.
set -uo pipefail
source "${REPO_ROOT:-/home/ubuntu/datasets}/lib/common.sh"
load_config
set +e
T="\`$DB\`.wikistat"
where="database = '$DB' AND table = 'wikistat'"
missing="$where AND active AND rows > 0 AND NOT hasAll(projections, ['by_month', 'total'])"

# The DROP waits for its own mutation, so the pool has to be open for it. It only relinks files.
log "dropping by_day"
ch_query "ALTER TABLE $T MODIFY SETTING number_of_free_entries_in_pool_to_execute_mutation = 0" || die "MODIFY SETTING failed"
ch_query "ALTER TABLE $T DROP PROJECTION IF EXISTS by_day" || die "DROP PROJECTION failed"

log "adding the projections"
ch_query "ALTER TABLE $T
    ADD PROJECTION IF NOT EXISTS by_month (SELECT toStartOfMonth(time), project, subproject, path, sum(hits) GROUP BY toStartOfMonth(time), project, subproject, path),
    ADD PROJECTION IF NOT EXISTS total (SELECT project, subproject, path, sum(hits) GROUP BY project, subproject, path)" || die "ADD PROJECTION failed"

pending="$(ch_query "SELECT count() FROM system.mutations WHERE $where AND NOT is_done AND command LIKE '%MATERIALIZE PROJECTION%'")" || die "could not read system.mutations"
left="$(ch_query "SELECT count() FROM system.parts WHERE $missing")" || die "could not read system.parts"
if [ "$pending" = 0 ] && [ "$left" != 0 ]; then
    # Closed first, or the pool starts as many as it has slots before the throttle looks.
    size="$(ch_query "SELECT value FROM system.metrics WHERE metric = 'BackgroundMergesAndMutationsPoolSize'")"
    ch_query "ALTER TABLE $T MODIFY SETTING number_of_free_entries_in_pool_to_execute_mutation = ${size:?}" || die "MODIFY SETTING failed"
    # One statement, so that the two are built in one pass over the table.
    ch_query "ALTER TABLE $T MATERIALIZE PROJECTION by_month, MATERIALIZE PROJECTION total" || die "MATERIALIZE failed"
fi
bash "${THROTTLE:-$REPO_ROOT/lib/throttle-mutations.sh}" "$DB.wikistat" "${1:-2}"

left="$(ch_query "SELECT count() FROM system.parts WHERE $missing")"
[ "$left" = 0 ] || die "${left:-?} part(s) without the projections"

# All hits before this month, from the table and from by_month. The condition is what selects the
# projection. Then total against by_month, both over everything; the update inserts
# meanwhile, so by_month is read before and after, until the two agree.
log "every part has them; comparing the sums"
m="$(ch_query "SELECT toStartOfMonth(today())")"
S="SETTINGS max_threads = 8"
base="$(ch_query "SELECT sum(hits) FROM $T WHERE time < toDateTime('$m 00:00:00') $S, optimize_use_projections = 0")"
month="$(ch_query "SELECT sum(hits) FROM $T WHERE toStartOfMonth(time) < '$m' $S, force_optimize_projection_name = 'by_month'")"
[ -n "$base" ] && [ "$base" = "$month" ] \
    || die "hits before $m differ: table [$base], by_month [$month]"
all_months="SELECT sum(hits) FROM $T WHERE toStartOfMonth(time) >= '2000-01-01' $S, force_optimize_projection_name = 'by_month'"
for try in 1 2 3 4 5; do
    a="$(ch_query "$all_months")"
    total="$(ch_query "SELECT sum(hits) FROM $T $S, force_optimize_projection_name = 'total'")"
    b="$(ch_query "$all_months")"
    [ "$a" = "$b" ] && break
done
[ -n "$total" ] && [ "$a" = "$b" ] && [ "$a" = "$total" ] || die "all hits differ: by_month [$a, $b], total [$total]"
log "done: $(ch_query "SELECT arrayStringConcat(groupArray(name || ' ' || size), ', ') FROM (SELECT name, formatReadableSize(sum(bytes_on_disk)) AS size FROM system.projection_parts WHERE $where AND active AND name IN ('by_month', 'total') GROUP BY name ORDER BY name)"); $base hits before $m in both"
