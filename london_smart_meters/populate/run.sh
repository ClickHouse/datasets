#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 24h
# The whole Low Carbon London archive: one 795 MB zip, 168 CSVs, 167 million readings. Safe to
# interrupt - the ledger records a file when it is in, and the next run takes the rest.
#
#   LSM_JOBS=4     files in flight (default 4)
#   LSM_ONLY=...   only this member
#
# The trial ended in February 2014 and the files have not changed since 2021, so this runs once
# and is done; update/run.sh exists to notice if that ever stops being true.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

zip="$WORK_DIR/lcl.zip"

if [ "${1:-}" = "--unit" ]; then
    lsm_load_file "$zip" "$2"
    exit $?
fi

ensure_prereqs clickhouse curl wget unzip python3
create_tables

fetch "$LSM_ZIP_URL" "$zip"
unzip -t "$zip" >/dev/null 2>&1 || die "the archive did not verify"
log "$(numfmt --to=iec "$(stat -c %s "$zip")") on disk, $(lsm_members "$zip" | wc -l) members"

# The tariff schedule first: it is seventeen thousand rows and it is what makes the big table an
# experiment rather than a recording, so it should be there before anyone looks.
if [ "$(table_rows london_smart_meters_tariff 2>/dev/null || echo 0)" -lt 17000 ]; then
    xlsx="$WORK_DIR/tariffs.xlsx"
    fetch "$LSM_TARIFF_URL" "$xlsx"
    lsm_load_tariff "$xlsx"
    rm -f "$xlsx"
    log "tariff schedule: $(table_rows london_smart_meters_tariff) half hours"
fi

done_f="$WORK_DIR/loaded.txt"
ch_query "SELECT file FROM \`$DB\`.london_smart_meters_files FINAL" 2>/dev/null | sort -u > "$done_f" || : > "$done_f"

units="$WORK_DIR/units.txt"; : > "$units"
while IFS= read -r m; do
    [ -n "$m" ] || continue
    [ -z "${LSM_ONLY:-}" ] || [ "$(basename "$m")" = "$LSM_ONLY" ] || continue
    grep -qxF "$(basename "$m")" "$done_f" && continue
    printf '%s\n' "$m" >> "$units"
done < <(lsm_members "$zip")

n="$(wc -l < "$units")"
[ "$n" -gt 0 ] || { log "every member is already loaded"; exit 0; }
log "$n file(s) to load, $LSM_JOBS at a time"

export DATASETS_NO_LOCK=1
# The member names contain a space ("Small LCL Data/..."), so xargs has to be told that a line is
# one argument rather than several.
xargs -P "$LSM_JOBS" -d '\n' -I{} "$DATASET_DIR/populate/run.sh" --unit "{}" < "$units"

log "done: $(table_rows london_smart_meters) readings from $(table_rows london_smart_meters_files) files"
