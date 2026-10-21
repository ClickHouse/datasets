#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 24h
# Loads the ASOS/METAR archive, one year at a time, from the Source Cooperative mirror.
#
# A YEAR IS THE UNIT. The mirror is partitioned year=1940 .. year=2026, one Parquet file each,
# and the recent ones are large - 2024 alone is 59.7 million observations. Loading year by year
# means an interrupted run resumes at the year it reached rather than at the beginning, and the
# ledger is the observations table itself: a year already present is skipped.
#
#   ASOS_FROM=1990 ASOS_TO=2000 asos/populate/run.sh    only those years
#   ASOS_REDO=1                                         reload years already present
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse aws
create_tables

years="$(asos_years)"
[ -n "$years" ] || die "the mirror listed no year partitions"
# $years unquoted on purpose: it is newline-separated and awk would otherwise see one line
# per year and print a range for each of them.
log "the mirror carries $(wc -w <<<"$years") year(s): $(echo $years | awk '{print $1" to "$NF}')"

loaded=0
for y in $years; do
    [ -z "${ASOS_FROM:-}" ] || [ "$y" -ge "$ASOS_FROM" ] || continue
    [ -z "${ASOS_TO:-}" ]   || [ "$y" -le "$ASOS_TO" ]   || continue
    if [ "${ASOS_REDO:-0}" != 1 ] && [ "$(asos_year_rows "$y")" != 0 ]; then
        continue
    fi
    asos_load_year "$y" || warn "$y: not loaded"
    loaded=$((loaded + 1))
done

[ "$loaded" = 0 ] && log "every selected year was already loaded"
asos_rebuild_stations
log "done: $(table_rows asos_observations) observations from $(table_rows asos_stations) stations"
