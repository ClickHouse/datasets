#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 12h
# The whole HS92 release: 2.3 GB zip, 8.4 GB of CSV, 29 years, 258.6 million flows.
#
#   BACI_JOBS=3      years in flight (default 3)
#   BACI_ONLY=2020   only this year
#   BACI_HS=HS22     a different nomenclature - read the note in lib.sh first
#
# Safe to interrupt: baci_years records whole years and a failed year undoes its own parts.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

if [ "${1:-}" = "--unit" ]; then
    baci_load_year "$2" "$3"
    exit $?
fi

ensure_prereqs clickhouse curl unzip
create_tables
baci_guard_version

zip="$WORK_DIR/BACI_${BACI_HS}_${BACI_VERSION}.zip"
dir="$WORK_DIR/baci"
fetch "$(baci_zip_url)" "$zip"
if [ ! -d "$dir" ]; then
    log "unpacking $(numfmt --to=iec "$(stat -c%s "$zip")")"
    mkdir -p "$dir"
    unzip -o -q "$zip" -d "$dir" || die "could not unpack the release"
fi
baci_load_codes "$dir"

mapfile -t done_years < <(baci_years_present)
todo=()
for csv in "$dir"/BACI_${BACI_HS}_Y*_${BACI_VERSION}.csv; do
    [ -e "$csv" ] || continue
    y="$(basename "$csv" | sed -E "s/^BACI_${BACI_HS}_Y([0-9]{4})_.*/\1/")"
    [ -n "${BACI_ONLY:-}" ] && [ "$y" != "$BACI_ONLY" ] && continue
    printf '%s\n' "${done_years[@]}" | grep -qx "$y" && continue
    todo+=("$y")
done
[ ${#todo[@]} -gt 0 ] || { log "every year is already loaded"; exit 0; }

# The children must not try to take the lock this process already holds.
export DATASETS_NO_LOCK=1
log "${#todo[@]} year(s) to load, $BACI_JOBS at a time"
printf '%s\n' "${todo[@]}" | xargs -P "$BACI_JOBS" -I{} "$DATASET_DIR/populate/run.sh" --unit "$dir" {}

rm -rf "$dir" "$zip"
log "done: $(table_rows baci) flows across $(table_rows baci_years) years"
