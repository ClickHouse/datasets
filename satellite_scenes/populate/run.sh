#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 12h
# Every scene of the four collections: ~62 million rows from ~470 GeoParquet files, 75 GB read
# straight out of Planetary Computer's blob container with url(). Nothing is staged on disk.
# A file is a unit of work and the ledger makes the run resumable; a re-run loads only the
# files it does not have, which is also exactly what the weekly update does.
#
#   SS_JOBS=3                   files in flight (default 3; the biggest takes ~8 GB on the writer)
#   SS_COLLECTIONS="..."        a subset of: sentinel-1-rtc sentinel-1-grd landsat-c2-l2 sentinel-2-l2a
#   SS_LIMIT=N                  smoke test: only the first N pending files. Not for a real load.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

if [ "${1:-}" = "--unit" ]; then
    ss_load_unit "$2" "$3" "$4" "$5"
    exit $?
fi

ensure_prereqs clickhouse curl python3
create_tables
ss_supersede_all

pending="$WORK_DIR/pending.tsv"
ss_pending > "$pending"
[ -z "${SS_LIMIT:-}" ] || { warn "SS_LIMIT=$SS_LIMIT: loading only part of the archive"; head -n "$SS_LIMIT" "$pending" > "$pending.l"; mv "$pending.l" "$pending"; }
n="$(grep -c . "$pending" || true)"
[ "$n" -gt 0 ] || { log "every export file is already loaded"; exit 0; }

export DATASETS_NO_LOCK=1
log "$n file(s) to load, $SS_JOBS at a time"
failed=0
# A failed file is retried by the next run, not this one: the usual cause is the network, and
# the failure is in the log either way. More than a handful means something is wrong with the
# loader or the source, not with one file, and the run says so.
# One argument per line: last_modified has a space in it, and plain xargs would split it in two.
tr '\t' '\n' < "$pending" | xargs -d '\n' -P "$SS_JOBS" -n 4 "$DATASET_DIR/populate/run.sh" --unit || failed=1
left="$(ss_pending | grep -cxFf "$pending" || true)"
log "done: $left of the $n file(s) still pending; $(table_rows satellite_scenes_sentinel2_l2a) Sentinel-2, $(table_rows satellite_scenes_landsat_c2_l2) Landsat, $(table_rows satellite_scenes_sentinel1_grd) S1 GRD, $(table_rows satellite_scenes_sentinel1_rtc) S1 RTC scenes"
[ "$failed" = 0 ] || [ "$left" -le 5 ] || die "$left file(s) failed to load"
