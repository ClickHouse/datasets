#!/usr/bin/env bash
# Adds the by_date projection of minicrawl.sql to the live table and builds it in the parts it has.
#
#   build-projection.sh [limit]     at most <limit> parts at a time (default 8)
#
# Run once, on 2026-12-23, queued behind the text index rebuild: that one compares SHOW CREATE with
# what it started from, and the two together would not fit in the writer's memory. Safe to run again:
# ADD is IF NOT EXISTS, and MATERIALIZE skips the parts that have the projection.
set -uo pipefail
source "${REPO_ROOT:-/home/ubuntu/datasets}/lib/common.sh"
load_config
set +e
T="\`$DB\`.minicrawl"
where="database = '$DB' AND table = 'minicrawl'"

while systemctl is-active -q text-index-pfor-minicrawl-runner; do sleep 600; done
# The unit can also have failed or been stopped with its mutation still going.
until [ "$(ch_query "SELECT count() FROM system.mutations WHERE $where AND NOT is_done")" = 0 ]; do sleep 600; done
[ "$(ch_query "SELECT count() FROM system.data_skipping_indices WHERE $where AND type = 'text'")" = 2 ] \
    || die "minicrawl does not have its two text indexes: the rebuild was left halfway"

log "adding the projection"
ch_query "ALTER TABLE $T MODIFY SETTING deduplicate_merge_projection_mode = 'rebuild', lightweight_mutation_projection_mode = 'rebuild'" || die "MODIFY SETTING failed"
ch_query "ALTER TABLE $T ADD PROJECTION IF NOT EXISTS by_date
          (SELECT * EXCEPT (text, converted_content, tags_attributes) ORDER BY date, domain)" || die "ADD PROJECTION failed"
# Closed first, or the pool starts as many as it has slots before the throttle looks.
size="$(ch_query "SELECT value FROM system.metrics WHERE metric = 'BackgroundMergesAndMutationsPoolSize'")"
ch_query "ALTER TABLE $T MODIFY SETTING number_of_free_entries_in_pool_to_execute_mutation = ${size:?}" || die "MODIFY SETTING failed"
ch_query "ALTER TABLE $T MATERIALIZE PROJECTION by_date" || die "MATERIALIZE failed"
bash "${THROTTLE:-$REPO_ROOT/lib/throttle-mutations.sh}" "$DB.minicrawl" "${1:-8}"

left="$(ch_query "SELECT count() FROM system.parts WHERE $where AND active AND rows > 0 AND NOT has(projections, 'by_date')")"
[ "$left" = 0 ] || die "$left part(s) without the projection"
# One day, both ways. (domain, server_time, http_code): cheap columns in either order.
day="$(ch_query "SELECT max(date) FROM $T")"
sum="SELECT count(), sum(cityHash64(domain, server_time, http_code)) FROM $T WHERE date = '$day'"
a="$(ch_query "$sum SETTINGS force_optimize_projection = 1")"
b="$(ch_query "$sum SETTINGS optimize_use_projections = 0")"
[ -n "$a" ] && [ "$a" = "$b" ] || die "$day differs: projection [$a], table [$b]"
log "done: $(ch_query "SELECT formatReadableSize(sum(bytes_on_disk)) FROM system.projection_parts WHERE $where AND active AND name = 'by_date'"), $day equal both ways"
