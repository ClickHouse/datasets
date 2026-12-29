#!/usr/bin/env bash
# Adds the by_txid projection of bitcoin_outputs.sql and bitcoin_inputs.sql to the live tables and
# builds it in the parts they have.
#
#   build-projection.sh [limit] [table...]     at most <limit> parts of a table at a time (default 2)
#
# Run once, on 2026-12-29. Safe to run again: ADD is IF NOT EXISTS, and MATERIALIZE skips the parts
# that have the projection. Parts loaded in the meantime get it as they are inserted.
set -uo pipefail
source "${REPO_ROOT:-/home/ubuntu/datasets}/lib/common.sh"
load_config
set +e
limit="${1:-2}"
[ $# -le 1 ] || tables="${*:2}"
size="$(ch_query "SELECT value FROM system.metrics WHERE metric = 'BackgroundMergesAndMutationsPoolSize'")"

for t in ${tables:=bitcoin_outputs bitcoin_inputs}; do
    T="\`$DB\`.\`$t\`"
    where="database = '$DB' AND table = '$t'"
    log "$t: adding the projection"
    ch_query "ALTER TABLE $T MODIFY SETTING deduplicate_merge_projection_mode = 'rebuild'" || die "$t: MODIFY SETTING failed"
    ch_query "ALTER TABLE $T ADD PROJECTION IF NOT EXISTS by_txid
              (SELECT _part_offset ORDER BY txid) WITH SETTINGS (index_granularity = 1024)" || die "$t: ADD PROJECTION failed"
    # Closed first, or the pool starts as many as it has slots before the throttle looks.
    ch_query "ALTER TABLE $T MODIFY SETTING number_of_free_entries_in_pool_to_execute_mutation = ${size:?}" || die "$t: MODIFY SETTING failed"
    # After an interrupted run the mutation goes on by itself, and only needs the throttle again.
    pending="$(ch_query "SELECT count() FROM system.mutations WHERE $where AND NOT is_done AND command LIKE '%MATERIALIZE PROJECTION by_txid%'")"
    [ "${pending:?}" -gt 0 ] || ch_query "ALTER TABLE $T MATERIALIZE PROJECTION by_txid" || die "$t: MATERIALIZE failed"
    bash "${THROTTLE:-$REPO_ROOT/lib/throttle-mutations.sh}" "$DB.$t" "$limit"

    left="$(ch_query "SELECT count() FROM system.parts WHERE $where AND active AND rows > 0 AND NOT has(projections, 'by_txid')")"
    [ "$left" = 0 ] || die "$t: $left part(s) without the projection"
    # The same 300 transactions with the projection and with the bloom filter alone.
    ids="SELECT txid FROM \`$DB\`.bitcoin_transactions WHERE block_number IN (200000, 500000, 800000) ORDER BY cityHash64(txid) LIMIT 300"
    sum="SELECT count(), sum(cityHash64(txid, value, script_hex)) FROM $T WHERE txid IN ($ids)"
    a="$(ch_query "$sum")"
    b="$(ch_query "$sum SETTINGS optimize_use_projections = 0, optimize_use_projection_filtering = 0")"
    [ -n "$a" ] && [ "${a%%[!0-9]*}" -gt 0 ] && [ "$a" = "$b" ] || die "$t differs: with the projection [$a], without [$b]"
    log "$t: $(ch_query "SELECT formatReadableSize(sum(bytes_on_disk)) FROM system.projection_parts WHERE $where AND active AND name = 'by_txid'"), 300 transactions equal both ways"
done
log "done: by_txid is in every part of $tables"
