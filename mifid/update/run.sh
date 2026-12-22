#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 23 * * * *
# timeout: 6h
# Hourly, and it has to be: Cboe's files can only be found on the day itself, the others are deleted
# after one or two days, and nobody keeps an archive.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse python3
create_tables
mkdir -p "$SPOOL"; touch "$EMPTY"
rc=0
# What a previous run has downloaded and not loaded goes first.
mifid_load_spool || rc=1
# Nasdaq has to be asked slowly, which takes most of the hour, so the others are loaded before it.
# A source that is down does not keep the rest from being loaded, but the run reports it.
for sources in DETR,DFRA,DXSC,DGAT,DEUR,DEEX,DPOW,CBOE,GETTEX NASDAQ; do
    { mifid_done "$(date -u -d '-5 days' +%Y%m%d)"; cat "$EMPTY"; } > "$WORK_DIR/done.tsv"
    MIFID_ONLY="$sources" python3 -I "$DATASET_DIR/collect.py" "$WORK_DIR/done.tsv" "$SPOOL" || rc=1
    mifid_load_spool || rc=1
done
awk -v from="$(date -u -d '-10 days' +%Y%m%d)" 'substr($2, 1, 8) >= from' "$EMPTY" > "$EMPTY.tmp" && mv "$EMPTY.tmp" "$EMPTY"
exit $rc
