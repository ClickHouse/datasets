#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 25 * * * *
# timeout: 2h
# GDELT publishes every fifteen minutes. Hourly is a reasonable compromise: the loader works a day
# at a time, so a run late in the day re-reads that day's earlier files, and the ledger keeps the
# older days from being touched at all.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl unzip
create_tables
# Today and yesterday only - a day already in the ledger is skipped, and today's is re-read so
# the quarter-hours published since the last run are picked up.
for kind in $GDELT_KINDS; do
    for d in $(date -u +%Y%m%d) $(date -u -d yesterday +%Y%m%d); do
        ch_query "ALTER TABLE \`$DB\`.gdelt_files DELETE WHERE kind='$kind' AND stem='$d'" >/dev/null 2>&1 || true
    done
done
exec "$DATASET_DIR/populate/run.sh"
