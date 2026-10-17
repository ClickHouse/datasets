#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 48h
# Every country, every year, every endpoint. About 2,500 requests of a few megabytes each, one at
# a time with an eight-second pause, so this takes the better part of a day and is meant to. It is
# safe to interrupt: the ledger records a (endpoint, country, year) when it is done and the next
# run starts where this one stopped.
#
#   EC_ONLY=public_power,price   only these endpoints
#   EC_COUNTRY=de,fr             only these countries or bidding zones
#   EC_FROM_YEAR=2020            start here instead of 2014
#   EC_REDO=1                    ignore the ledger
#
# The grid frequency is not in the default set. It is 140 million rows in about 1,600 requests of
# its own - the endpoint serves at most three days at a time - and a day of it is worth more as a
# separate, resumable run than as a thing that blocks every other endpoint behind it:
#
#   EC_ONLY=frequency energy_charts/populate/run.sh
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

# A worker: one unit, invoked by xargs below and recursively by this same script.
if [ "${1:-}" = "--unit" ]; then
    ec_load_unit "$2" "$3" "$4"
    exit $?
fi

ensure_prereqs clickhouse curl python3
create_tables

this_year="$(date -u +%Y)"
endpoints="${EC_ONLY:-public_power,price,cbet,cbpf,installed_power}"

# What the ledger already has. A past year is never asked for again; the current one is, because
# it is still being written to.
done_f="$WORK_DIR/loaded.txt"
ch_query "SELECT endpoint || ' ' || country || ' ' || toString(year)
          FROM \`$DB\`.energy_charts_loaded FINAL" 2>/dev/null | sort -u > "$done_f" || : > "$done_f"
[ "${EC_REDO:-0}" = 1 ] && : > "$done_f"

units="$WORK_DIR/units.txt"; : > "$units"
for endpoint in ${endpoints//,/ }; do
    # Frequency has neither countries nor years: one sensor, and a unit is a single day,
    # because the endpoint refuses a wider interval. 2022-05-01 is where the archive starts.
    if [ "$endpoint" = frequency ]; then
        d="${EC_FREQ_FROM:-2022-05-01}"
        last="$(date -u -d yesterday +%F)"
        while [[ "$d" < "$last" || "$d" == "$last" ]]; do
            grep -qx "frequency $d 0" "$done_f" || printf 'frequency\t%s\t0\n' "$d" >> "$units"
            d="$(date -u -d "$d + 1 day" +%F)"
        done
        continue
    fi

    # The keys: countries for everything except prices, which are per bidding zone.
    if [ "$endpoint" = price ]; then
        mapfile -t keys < <(if [ -n "${EC_COUNTRY:-}" ]; then tr ',' '\n' <<<"$EC_COUNTRY"; else ec_zones; fi)
    else
        mapfile -t keys < <(if [ -n "${EC_COUNTRY:-}" ]; then tr ',' '\n' <<<"$EC_COUNTRY"; else ec_countries; fi)
    fi
    [ ${#keys[@]} -gt 0 ] || die "$endpoint: no keys to load"
    log "$endpoint: ${#keys[@]} key(s)"

    for key in "${keys[@]}"; do
        [ -n "$key" ] || continue

        # installed_power has no years - it is one request per time step, covering everything.
        if [ "$endpoint" = installed_power ]; then
            ec_refresh_series installed_power "country=$key&time_step=yearly" "$key" >/dev/null || {
                log "$endpoint/$key: no metadata, skipping"; continue; }
            # The ledger records these as installed_power_yearly / installed_power_monthly,
            # there being no year to tell one unit from the other.
            for step in yearly monthly; do
                grep -qx "${endpoint}_$step $key 0" "$done_f" && continue
                printf '%s\t%s\t%s\n' "$endpoint" "$key" "$step" >> "$units"
            done
            continue
        fi

        # Everything else: ask v2 once for the series ids, the units, the licence and the first
        # timestamp the source has, then enqueue a year at a time from there.
        local_from=""
        if [ "$endpoint" = price ]; then
            meta="$(ec_refresh_series price "bzn=$(python3 -c 'import urllib.parse,sys;print(urllib.parse.quote(sys.argv[1]))' "$key")&start=$this_year-01-01&end=$this_year-01-01" "$key" || true)"
        else
            meta="$(ec_refresh_series "$endpoint" "country=$key&start=$this_year-01-01&end=$this_year-01-01" "$key" || true)"
        fi
        if [ -z "$meta" ]; then
            log "$endpoint/$key: the API describes no series here, skipping"
            continue
        fi
        local_from="$(cut -f1 <<<"$meta")"

        # A price zone whose licence forbids republication is dropped here rather than once per
        # year: the licence is per zone, the v2 metadata request has already told us what it is,
        # and asking the API for twelve years of data we are going to throw away is rude.
        # ec_load_unit checks again on the response itself, because that is the copy of the
        # licence that actually came with the data.
        if [ "$endpoint" = price ]; then
            lic="$(cut -f2 <<<"$meta")"
            case "$lic" in
                "$EC_OPEN_LICENSE"*) ;;
                *) log "price/$key: not loaded, the source licenses this zone as: ${lic:0:50}…"
                   continue ;;
            esac
        fi

        # available_from is about the interval just asked for, not the whole history, so it is a
        # sanity check rather than a start date. The start date is EC_FROM_YEAR and the years with
        # nothing in them cost one request each, once, and are then in the ledger forever.
        for ((y = EC_FROM_YEAR; y <= this_year; y++)); do
            [ "$y" -lt "$this_year" ] && grep -qx "$endpoint $key $y" "$done_f" && continue
            printf '%s\t%s\t%s\n' "$endpoint" "$key" "$y" >> "$units"
        done
    done
done

n="$(wc -l < "$units")"
[ "$n" -gt 0 ] || { log "everything the ledger knows about is already loaded"; exit 0; }
log "$n unit(s) to load, $EC_JOBS at a time, ${EC_PAUSE}s between requests"

export DATASETS_NO_LOCK=1
tr '\t' ' ' < "$units" | xargs -P "$EC_JOBS" -L1 "$DATASET_DIR/populate/run.sh" --unit || true

log "done: $(table_rows energy_charts) power rows, $(table_rows energy_charts_price) prices, $(table_rows energy_charts_cross_border) flows"
