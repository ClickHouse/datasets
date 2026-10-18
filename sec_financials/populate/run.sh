#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 24h
# Every quarter the SEC has published, 2009Q1 onwards: ~8 GB of zips, ~220 million facts.
#
#   SEC_ONLY=2024q1     just this quarter
#   SEC_FIRST_YEAR=2020 start later
#
# Safe to interrupt: sec_financials_quarters records whole quarters, and a quarter that fails
# part way undoes every insert it had already landed.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

if [ "${1:-}" = "--unit" ]; then
    sec_load_quarter "$2"
    exit $?
fi

ensure_prereqs clickhouse curl unzip
create_tables

mapfile -t loaded < <(sec_quarters_loaded)
todo=()
while read -r q; do
    [ -n "${SEC_ONLY:-}" ] && [ "$q" != "$SEC_ONLY" ] && continue
    printf '%s\n' "${loaded[@]}" | grep -qx "$q" && continue
    todo+=("$q")
done < <(sec_quarters_available)
[ ${#todo[@]} -gt 0 ] || { log "every published quarter is already loaded"; exit 0; }

export DATASETS_NO_LOCK=1
log "${#todo[@]} quarter(s) to load, $SEC_JOBS at a time"
printf '%s\n' "${todo[@]}" | xargs -P "$SEC_JOBS" -I{} "$DATASET_DIR/populate/run.sh" --unit {}
log "done: $(table_rows sec_financials) facts across $(table_rows sec_financials_quarters) quarters"
