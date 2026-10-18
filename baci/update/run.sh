#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 20 6 1 * *
# timeout: 12h
# Monthly, and almost always a no-op: CEPII releases BACI about once a year, in January.
#
# A release is not an increment. CEPII re-estimates the reconciliation over the whole history, so
# V202601 disagrees with V202501 about 2010 - by small amounts, but everywhere. Appending the new
# one would double every year and mixing them would be wrong in a way no row count could see. So
# this only reports that a new release exists; moving to it is a deliberate truncate-and-reload,
# which takes hours and should not happen behind anybody's back.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs curl

have="$(baci_loaded_version)"
[ -n "$have" ] || { log "nothing loaded yet; run populate"; exit 0; }

# Walk forward from the loaded release looking for a newer yearly stamp.
found=""
for y in $(seq "$(( ${have:0:4} + 1 ))" "$(( $(date -u +%Y) + 1 ))"); do
    for m in 01 02 03 04 05 06 07 08 09 10 11 12; do
        url="$BACI_BASE/BACI_${BACI_HS}_V${y}${m}.zip"
        code="$(curl -sS -o /dev/null -w '%{http_code}' -I -L --max-time 60 "$url" 2>/dev/null)"
        [ "$code" = 200 ] && { found="${y}${m}"; break 2; }
    done
done

if [ -z "$found" ]; then
    log "release $have is still the newest"
    exit 0
fi
warn "CEPII has published release $found; the tables hold $have.
  A release restates the whole history, so this is a reload rather than an append:
      BACI_VERSION=V$found baci/populate/run.sh      # after truncating baci and baci_years
  Nothing has been changed."
