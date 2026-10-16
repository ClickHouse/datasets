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

# Record the collectors as they are discovered, so a reader can see what exists without listing
# two archives.
log "discovering collectors"
while IFS=$'\t' read -r c project base; do
    [ -n "$c" ] || continue
    months="$(bgp_months "$c" || true)"
    [ -n "$months" ] || continue
    ch_query "INSERT INTO \`$DB\`.bgp_collectors (collector, project, base_url, first_month, last_month)
              VALUES ('$c', '$project', '$base', '$(head -1 <<<"$months")', '$(tail -1 <<<"$months")')" >/dev/null
done < <(bgp_discover)
log "$(table_rows bgp_collectors) collectors known"

done_f="$WORK_DIR/done.txt"
ch_query "SELECT kind || ' ' || collector || ' ' || toString(day) FROM \`$DB\`.bgp_files FINAL" \
    2>/dev/null | sort -u > "$done_f" || : > "$done_f"

units=()
for kind in $BGP_KINDS; do
    case "$kind" in
        ribs)    collectors="${BGP_RIB_COLLECTORS:-$(bgp_discover | cut -f1 | tr '\n' ' ')}" ;;
        updates) collectors="$BGP_UPDATE_COLLECTORS" ;;
    esac
    for c in $collectors; do
        n=0
        for ym in $(bgp_months "$c"); do
            first="${ym/./-}-01"
            last="$(date_add "$first" '1 MONTH')"
            [ -z "$BGP_TO" ] || [ "$first" \< "$BGP_TO" ] || continue
            d="$first"
            while [ "$d" \< "$last" ]; do
                day="$d"; d="$(date_add "$d" '1 DAY')"
                [ "$day" \> "$(today_utc)" ] && break
                [ -z "$BGP_FROM" ] || [ ! "$day" \< "$BGP_FROM" ] || continue
                [ -z "$BGP_TO" ] || [ ! "$day" \> "$BGP_TO" ] || continue
                grep -qx "$kind $c $day" "$done_f" && continue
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
