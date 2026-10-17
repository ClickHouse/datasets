#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 72h
# Every 1-year PUMS vintage from 2017, plus the newest 5-year: about 830 zips, 40 GB, 80 million
# person records and 35 million housing records. Safe to interrupt; the ledger remembers files.
#
#   PUMS_JOBS=3              files in flight (default 3)
#   PUMS_ONLY=person         only this record type
#   PUMS_STATE=ri,ma         only these states
#   PUMS_VINTAGE=2024        only this vintage
#   PUMS_FROM_VINTAGE=2021   start here instead of 2017
#   PUMS_REDO=1              ignore the ledger
#
# The data dictionaries are loaded first. They are what make the codes readable and what records
# the schema drift, and they are two small CSVs per vintage.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

if [ "${1:-}" = "--unit" ]; then
    pums_load "$2" "$3" "$4" "$5"
    exit $?
fi

ensure_prereqs clickhouse curl wget unzip python3
create_tables

latest="$(pums_vintages | tail -1)"
log "the server's newest vintage is $latest"

# What to load: 1-year for every vintage from PUMS_FROM_VINTAGE, and the newest 5-year only.
combos=""
for v in $(pums_vintages); do
    [ "$v" -ge "$PUMS_FROM_VINTAGE" ] || continue
    [ -z "${PUMS_VINTAGE:-}" ] || [ "$v" = "$PUMS_VINTAGE" ] || continue
    # 2020 has no 1-year file: the Bureau did not release standard 2020 1-year estimates.
    [ "$v" = 2020 ] || combos="$combos $v:1-Year"
done
[ -n "${PUMS_VINTAGE:-}" ] && [ "$PUMS_VINTAGE" != "$latest" ] || combos="$combos $latest:5-Year"

done_f="$WORK_DIR/loaded.txt"
ch_query "SELECT toString(vintage) || ' ' || period || ' ' || record_type || ' ' || state
          FROM \`$DB\`.acs_pums_files FINAL" 2>/dev/null | sort -u > "$done_f" || : > "$done_f"
[ "${PUMS_REDO:-0}" = 1 ] && : > "$done_f"

mapfile -t states < <(if [ -n "${PUMS_STATE:-}" ]; then tr ',' '\n' <<<"$PUMS_STATE"; else tr ' ' '\n' <<<"$PUMS_STATES"; fi)

units="$WORK_DIR/units.txt"; : > "$units"
for combo in $combos; do
    v="${combo%%:*}"; p="${combo##*:}"
    # The dictionary, and with it the record-type membership of every variable. Rhode Island is
    # the smallest state and its headers are the same as every other state's, so it is what the
    # record types are read from.
    dict="$(pums_load_dict "$v" "$p" || true)"
    if [ -n "$dict" ]; then
        phdr="$WORK_DIR/hdr-$v-$p-person.txt"; hhdr="$WORK_DIR/hdr-$v-$p-household.txt"
        for rt in person household; do
            out="$WORK_DIR/hdr-$v-$p-$rt.txt"
            if [ ! -s "$out" ]; then
                z="$WORK_DIR/hdr-$v-$p-$rt.zip"
                # `unzip -p | head -1` makes unzip die of SIGPIPE, which is 141, which under
                # `set -e -o pipefail` takes the whole script with it. Unpack, then read.
                if FETCH_FORCE=1 fetch "$(pums_url "$v" "$p" "$rt" ri)" "$z" 2>/dev/null; then
                    tmpd="$WORK_DIR/hdr-$v-$p-$rt.d"; rm -rf "$tmpd"; mkdir -p "$tmpd"
                    unzip -o -q -j "$z" '*.csv' -d "$tmpd" 2>/dev/null || true
                    f="$(find "$tmpd" -name '*.csv' | head -1)"
                    [ -z "$f" ] || head -1 "$f" | tr -d '\r' > "$out"
                    rm -rf "$tmpd"
                fi
                rm -f "$z"
            fi
        done
        if [ -s "$phdr" ] && [ -s "$hhdr" ]; then
            pums_write_dict "$v" "$p" "$dict" "$phdr" "$hhdr" \
                && log "$v/$p: dictionary loaded"
        fi
    fi

    for rt in $(tr ',' ' ' <<<"${PUMS_ONLY:-person household}"); do
        for st in "${states[@]}"; do
            [ -n "$st" ] || continue
            grep -qx "$v $p $rt $st" "$done_f" && continue
            printf '%s %s %s %s\n' "$v" "$p" "$rt" "$st" >> "$units"
        done
    done
done

n="$(wc -l < "$units")"
[ "$n" -gt 0 ] || { log "every published file is already loaded"; exit 0; }
log "$n file(s) to load, $PUMS_JOBS at a time"

export DATASETS_NO_LOCK=1
xargs -P "$PUMS_JOBS" -L1 "$DATASET_DIR/populate/run.sh" --unit < "$units" || true

log "done: $(table_rows acs_pums_person) person rows, $(table_rows acs_pums_household) household rows"
