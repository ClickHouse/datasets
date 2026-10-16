#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 2000h
# The RouteViews and RIPE RIS MRT archives, a collector-day at a time. This is the largest dataset
# in the collection and it does not finish quickly; it is safe to interrupt at any point, and the
# ledger means a restart costs nothing.
#
#   BGP_JOBS=8                        collector-days in flight
#   BGP_KINDS="ribs"                  only this kind
#   BGP_RIB_COLLECTORS="route-views2" only these (empty = all)
#   BGP_UPDATE_COLLECTORS="rrc00"     only these (defaults to the two flagship collectors)
#   BGP_FROM=2015-01-01 BGP_TO=...    restrict the span
#
# Work is ordered ribs before updates, and within a kind oldest day first, so that an interrupted
# run leaves a complete history of what it did reach rather than a scattering of recent days.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

if [ "${1:-}" = "--unit" ]; then
    bgp_load_unit "$2" "$3" "$4"
    exit $?
fi
# Prints every collector the two archives actually hold data for, space separated - so that
# widening the update scope to all of them is one substitution rather than a list to maintain.
if [ "${1:-}" = "--collectors" ]; then
    bgp_discover | cut -f1 | tr '\n' ' '; echo
    exit 0
fi

ensure_prereqs clickhouse curl
command -v bgpdump >/dev/null 2>&1 || apt_install bgpdump
create_tables

# Record the collectors, so a reader can see what exists without listing two archives. Written as
# one INSERT rather than sixty: a round trip per collector was most of the time this script spent
# before it loaded anything, and the whole point of the table is that it is small.
if [ ! -s "$STATE_DIR/collectors-recorded" ] || \
   [ "$(( $(date +%s) - $(stat -c %Y "$STATE_DIR/collectors-recorded") ))" -gt 604800 ]; then
    log "discovering collectors"
    values=""
    while IFS=$'\t' read -r c project base; do
        [ -n "$c" ] || continue
        months="$(bgp_months "$c" || true)"
        [ -n "$months" ] || continue
        values="$values${values:+,}('$c','$project','$base','$(head -1 <<<"$months")','$(tail -1 <<<"$months")')"
    done < <(bgp_discover)
    if [ -n "$values" ]; then
        ch_query "INSERT INTO \`$DB\`.bgp_collectors (collector, project, base_url, first_month, last_month)
                  VALUES $values" >/dev/null
        touch "$STATE_DIR/collectors-recorded"
    fi
    log "$(table_rows bgp_collectors) collectors known"
fi

# The ledger is read into an associative array rather than grepped per day. There are ~3,000 days
# per collector and ~60 collectors, so a `grep -qx` in that loop is 180,000 forks - which was
# four minutes of pure CPU per collector before a single row was loaded.
declare -A loaded=()
while IFS= read -r k; do [ -n "$k" ] && loaded["$k"]=1; done < <(
    ch_query "SELECT kind || ' ' || collector || ' ' || toString(day) FROM \`$DB\`.bgp_files FINAL" 2>/dev/null || true)
log "${#loaded[@]} collector-day(s) already in the ledger"

units=()
for kind in $BGP_KINDS; do
    case "$kind" in
        ribs)    collectors="${BGP_RIB_COLLECTORS:-$(bgp_discover | cut -f1 | tr '\n' ' ')}" ;;
        updates) collectors="$BGP_UPDATE_COLLECTORS" ;;
    esac
    for c in $collectors; do
        n=0
        today="$(today_utc)"
        for ym in $(bgp_months "$c"); do
            # The days of a month come from one `date` call for the month's length, not one per
            # day. date_add runs clickhouse-local, and at ~3,000 days across ~60 collectors that
            # is 180,000 processes: the enumeration was taking minutes per collector and had not
            # loaded a single row.
            first="${ym/./-}-01"
            [ -z "$BGP_TO" ] || [ "$first" \< "$BGP_TO" ] || continue
            for dd in $(seq -w 1 "$(date -u -d "$first +1 month -1 day" +%d)"); do
                day="${ym/./-}-$dd"
                [ "$day" \> "$today" ] && break
                [ -z "$BGP_FROM" ] || [ ! "$day" \< "$BGP_FROM" ] || continue
                [ -z "$BGP_TO" ] || [ ! "$day" \> "$BGP_TO" ] || continue
                [ -n "${loaded[$kind $c $day]:-}" ] && continue
                units+=("$kind $c $day")
                n=$((n + 1))
            done
        done
        log "$kind $c: $n day(s) to load"
    done
done
[ ${#units[@]} -gt 0 ] || { log "every collector-day is already loaded"; exit 0; }

export DATASETS_NO_LOCK=1
log "${#units[@]} collector-day(s) to load, $BGP_JOBS at a time"
printf '%s\n' "${units[@]}" | xargs -P "$BGP_JOBS" -L1 "$DATASET_DIR/populate/run.sh" --unit
log "done: $(table_rows bgp_ribs) rib rows, $(table_rows bgp_updates) update rows"
