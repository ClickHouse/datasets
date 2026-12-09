#!/usr/bin/env bash
# Rebuild every text index of the given tables so their posting lists use PFOR (the 26.12 default).
#
#   lib/text-index-pfor.sh <db.table> ...
#
# Run once on 2026-12-08 over the 51 tables holding pre-26.12 parts (systemd units
# text-index-pfor-runner and text-index-pfor-minicrawl-runner, log logs/text-index-pfor.log).
# Table definitions are unchanged: PFOR comes from the server default, which 26.12 sets.
#
# Text indexes built before the writer moved to 26.12 (2026-12-01 16:43) use codec `none`.
# MATERIALIZE INDEX alone does not rewrite an index a part already has, so per table:
#   1. lower number_of_free_entries_in_pool_to_execute_mutation to 0 on this table only - the
#      writer's pool is nearly always busy, and at the default of 20 mutations never start;
#   2. DROP every text index and ADD it back with the identical definition, in the original
#      order, in ONE ALTER (text indexes are last in every table, so the order is preserved);
#   3. MATERIALIZE them, and wait for the mutation;
#   4. reset the setting, and require SHOW CREATE to be byte-identical to before.
# Between 2 and the end of 3 a part has no text index - queries stay correct, only slower.
set -uo pipefail
source /home/ubuntu/datasets/lib/common.sh
load_config
set +e

SETTING=number_of_free_entries_in_pool_to_execute_mutation

convert() {
    local fq="$1" db="${1%%.*}" t="${1#*.}" before after drops adds mats sizes_before sizes_after
    local touched_setting=0 started fails
    log "$fq: start"
    before="$(ch_query "SHOW CREATE TABLE \`$db\`.\`$t\`")" || { warn "$fq: SHOW CREATE failed"; return 1; }

    # The text indexes in definition order, as `name<TAB>expr<TAB>type_full<TAB>granularity`.
    local rows; rows="$(ch_query "SELECT name, expr, type_full, granularity FROM system.data_skipping_indices
                                   WHERE database = '$db' AND table = '$t' AND type = 'text' FORMAT TSVRaw")"
    [ -n "$rows" ] || { warn "$fq: no text index"; return 1; }
    drops=""; adds=""; mats=""
    while IFS=$'\t' read -r name expr type_full gran; do
        drops+="DROP INDEX \`$name\`, "
        adds+="ADD INDEX \`$name\` $expr TYPE $type_full GRANULARITY $gran, "
        mats+="MATERIALIZE INDEX \`$name\`, "
    done <<< "$rows"
    drops="${drops%, }"; adds="${adds%, }"; mats="${mats%, }"
    sizes_before="$(ch_query "SELECT groupArray(concat(name, '=', formatReadableSize(data_compressed_bytes)))
                              FROM system.data_skipping_indices WHERE database = '$db' AND table = '$t' AND type = 'text'")"
    log "$fq: index sizes before: $sizes_before"

    if ! grep -q "$SETTING" <<< "$before"; then
        ch_query "ALTER TABLE \`$db\`.\`$t\` MODIFY SETTING $SETTING = 0" || { warn "$fq: MODIFY SETTING failed"; return 1; }
        touched_setting=1
    fi

    if ! ch_query "ALTER TABLE \`$db\`.\`$t\` $drops, $adds"; then
        warn "$fq: DROP/ADD failed - nothing changed"
        [ "$touched_setting" = 1 ] && ch_query "ALTER TABLE \`$db\`.\`$t\` RESET SETTING $SETTING"
        return 1
    fi
    started="$(ch_query "SELECT now()")"
    # From here a failure must not leave the indexes unbuilt: keep retrying the MATERIALIZE.
    until ch_query "ALTER TABLE \`$db\`.\`$t\` $mats"; do
        warn "$fq: MATERIALIZE failed to start; retrying in 60 s"; sleep 60
    done
    log "$fq: materializing ($mats)"
    while :; do
        local pending; pending="$(ch_query "SELECT count(), sum(parts_to_do), any(latest_fail_reason) FROM system.mutations
                     WHERE database = '$db' AND table = '$t' AND NOT is_done AND create_time >= '$started'
                       AND position(command, 'MATERIALIZE INDEX') > 0 FORMAT TSV")"
        [ "${pending%%$'\t'*}" = 0 ] && break
        log "$fq: pending [mutations, parts, last failure]: $pending | memory $(ch_query "SELECT formatReadableSize(value) FROM system.metrics WHERE metric = 'MemoryTracking'")"
        sleep 60
    done

    [ "$touched_setting" = 1 ] && ch_query "ALTER TABLE \`$db\`.\`$t\` RESET SETTING $SETTING"
    after="$(ch_query "SHOW CREATE TABLE \`$db\`.\`$t\`")"
    if [ "$before" != "$after" ]; then
        warn "$fq: SHOW CREATE differs from before:"
        diff <(printf '%s\n' "$before") <(printf '%s\n' "$after") >&2
        return 1
    fi
    sizes_after="$(ch_query "SELECT groupArray(concat(name, '=', formatReadableSize(data_compressed_bytes)))
                             FROM system.data_skipping_indices WHERE database = '$db' AND table = '$t' AND type = 'text'")"
    fails="$(ch_query "SELECT count() FROM system.data_skipping_indices WHERE database = '$db' AND table = '$t'
                       AND type = 'text' AND data_compressed_bytes = 0")"
    if [ "$fails" != 0 ] && [ "$(ch_query "SELECT count() FROM \`$db\`.\`$t\`")" != 0 ]; then
        warn "$fq: $fails text index(es) hold no data after the rebuild"
        return 1
    fi
    log "$fq: done; index sizes after: $sizes_after"
}

failed=0
for fq in "$@"; do convert "$fq" || failed=$((failed + 1)); done
log "all done, $failed failure(s)"
[ "$failed" = 0 ]
