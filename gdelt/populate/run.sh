#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 720h
# All of GDELT, oldest first, a day at a time. 1.22 million files and ~3.2 TB compressed, so this
# is a job of weeks. Safe to interrupt: gdelt_files remembers every file that landed.
#
#   GDELT_JOBS=32              days in flight (default 32)
#   GDELT_KINDS="events"       only these kinds, smallest first by default
#   GDELT_DAYS=30              stop after this many days
#
# Kinds are ordered smallest first on purpose. events and mentions together are 110 GB and answer
# most of what GDELT is used for; gkg is 2.88 TB and can grind afterwards without holding them up.
#
# On the default of 32: the GKG inserts spend their time waiting on object storage, not computing
# - cores_used is 0.04 while each writes over a gigabyte - so throughput is bought with
# concurrency, and it scales cleanly once the local disk is out of the way:
#
#   8 jobs, extracting zips    8,593 rows/s,  4% iowait
#  24 jobs, extracting zips   13,157 rows/s, 42% iowait   <- disk-bound, not worth it
#  16 jobs, reading in place  13,689 rows/s,  0% iowait
#  40 jobs, reading in place  27,548 rows/s,  3% iowait, 113-129 GiB of a 161 GiB cap
#
# 40 works and is stable, but it sits at 70-80% of the server's memory cap with openintel's
# multi-gigabyte inserts running alongside. 32 keeps a real margin: an OOM would take the server
# down and every other backfill with it, which costs far more than the last 20% of GDELT.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

if [ "${1:-}" = "--unit" ]; then
    gdelt_load_unit "$2" "$3"
    exit $?
fi

ensure_prereqs clickhouse curl unzip
create_tables

units=()
for kind in $GDELT_KINDS; do
    done_f="$WORK_DIR/done-$kind.txt"
    ch_query "SELECT DISTINCT version || ':' || stem FROM \`$DB\`.gdelt_files FINAL WHERE kind = '$kind'" \
        2>/dev/null | sort -u > "$done_f" || : > "$done_f"
    n=0
    while IFS= read -r unit; do
        [ -n "$unit" ] || continue
        grep -qx "$unit" "$done_f" && continue
        units+=("$kind $unit"); n=$((n+1))
    done < <(gdelt_units "$kind")
    log "$kind: $n days to load ($(wc -l < "$done_f") already done)"
done
[ ${#units[@]} -gt 0 ] || { log "every day is already loaded"; exit 0; }
[ -z "${GDELT_DAYS:-}" ] || units=("${units[@]:0:$GDELT_DAYS}")

export DATASETS_NO_LOCK=1
jobs="${GDELT_JOBS:-32}"
log "${#units[@]} days to load, $jobs at a time"
printf '%s\n' "${units[@]}" | xargs -P "$jobs" -L1 "$DATASET_DIR/populate/run.sh" --unit
log "done: $(table_rows gdelt_events) events, $(table_rows gdelt_mentions) mentions, $(table_rows gdelt_gkg) gkg"
