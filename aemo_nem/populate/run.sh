#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 2000h
# Every file of AEMO's monthly archive that is not loaded yet, core tables first. See aemo_nem/lib.sh.
#
#   AEMO_SCOPE=core            only what was generated, consumed and traded, and the registration tables
#   AEMO_TABLES=aemo_station   only these tables (comma-separated)
#   AEMO_FROM=2026_10 AEMO_TO=2026_11   only these months; for smoke tests
#   AEMO_JOBS=2                batches at once, one connection each; the site refuses more than a few
#   AEMO_MAX_FAILURES=10       stop the run after this many failed batches
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

if [ "${1:-}" = "--unit" ]; then
    f="$WORK_DIR/failures"
    [ "$(wc -l < "$f")" -lt "${AEMO_MAX_FAILURES:-10}" ] || exit 255
    rc=0; aemo_load_batch "$2" || rc=$?
    [ "$rc" != 0 ] || { rm -f "$2"; exit 0; }
    echo "$2" >> "$f"
    # 75: the site refused us. 255 makes xargs stop launching batches.
    [ "$rc" != 75 ] || { warn "the site is refusing us; stopping"; exit 255; }
    exit 1
fi

ensure_prereqs clickhouse python3
command -v unzip >/dev/null || apt_install unzip
create_tables
: > "$WORK_DIR/failures"
n="$(aemo_plan)" || die "could not plan the load"
log "$n batches to load, $AEMO_JOBS at a time"
if [ "$n" -gt 0 ]; then
    export DATASETS_NO_LOCK=1
    find "$WORK_DIR/plan" -type f | sort | xargs -P "$AEMO_JOBS" -n 1 "$SCRIPT_PATH" --unit || true
fi
failed="$(wc -l < "$WORK_DIR/failures")"
left="$(find "$WORK_DIR/plan" -type f | wc -l)"
log "$(ch_query "SELECT count(), sum(rows) FROM \`$DB\`.aemo_files FINAL" | awk '{ printf "%d files, %d rows", $1, $2 }') loaded; $failed batch(es) failed, $left left"
[ "$left" = 0 ]
