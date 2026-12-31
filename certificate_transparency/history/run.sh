#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 60d
# Copies the entries fetched before the cutoff from the Cloud service in CT_CH_* (config.env), newest first, in units of whole hours of `timestamp`, each checked against the source.
#
# The source is ordered by (log, index) and has no index on timestamp, but a log hands out its
# indexes in the order of time, so the smallest and largest index of every log in every hour, read
# once per month (46 s for November 2026), turn an hour into a set of primary key ranges: across the
# hours of that month the ranges hold no more than the rows wanted. A unit is one hour of the recent
# months, 10 to 20 million rows, and as many hours of the early ones as make up CT_UNIT_ROWS.
#
# `touch .state/certificate_transparency/stop` ends the run after the units in flight.
# CT_ONLY=<YYYYMMDDHH> loads the one unit that starts at that hour: a test of the whole path.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse
cloud_require
create_tables
ct_prepare
rm -f "$STATE_DIR/stop"

cutoff="$(ct_cutoff)"; [ -n "$cutoff" ] || die "no cutoff"
fetched="timestamp_fetched < toDateTime64('$cutoff', 3, 'UTC')"
log "copying the entries fetched before $cutoff"

PLAN="$STATE_DIR/plan"; mkdir -p "$PLAN"
if [ ! -s "$PLAN/months" ]; then
    cloud_client --query "SELECT toYYYYMM(timestamp) AS m, count() FROM \`$CLOUD_DB\`.certificate_log GROUP BY m ORDER BY m DESC
                          SETTINGS optimize_use_implicit_projections = 1 FORMAT TSV" > "$PLAN/months.tmp" || die "could not list the months"
    [ -s "$PLAN/months.tmp" ] || die "the source has no months"
    mv "$PLAN/months.tmp" "$PLAN/months"
fi

# plan_month <YYYYMM>: <month>.ranges (hour, log, first index, last index, rows) and <month>.units
# (from, to, rows), written once: the ledger names units by their first hour.
plan_month() {
    local m="$1"
    [ ! -e "$PLAN/$m.units" ] || return 0
    CT_CLOUD_THREADS=8 ct_cloud --query "SELECT toUnixTimestamp(toStartOfHour(timestamp)) AS h, provider, min(log_id), max(log_id), count()
        FROM \`$CLOUD_DB\`.certificate_log WHERE toYYYYMM(timestamp) = $m AND $fetched GROUP BY h, provider ORDER BY h, provider FORMAT TSV" \
        > "$PLAN/$m.ranges.tmp" || return 1
    mv "$PLAN/$m.ranges.tmp" "$PLAN/$m.ranges"
    awk -F'\t' -v OFS='\t' -v T="${CT_UNIT_ROWS:-12000000}" '
        $1 != h { if (h != "" && n >= T) { print a, h + 3600, n; n = 0; a = $1 }; if (h == "") a = $1; h = $1 }
        { n += $5 }
        END { if (n) print a, h + 3600, n }' "$PLAN/$m.ranges" > "$PLAN/$m.units.tmp"
    mv "$PLAN/$m.units.tmp" "$PLAN/$m.units"
    log "$m: $(wc -l < "$PLAN/$m.units") units, $(awk -F'\t' '{ s += $3 } END { printf "%d", s }' "$PLAN/$m.units") rows"
}

# unit_cond <month> <from> <to>: the logs' index ranges over the unit's hours, and the exact times.
unit_cond() {
    awk -F'\t' -v a="$2" -v b="$3" '
        $1 >= a && $1 < b { if (!($2 in lo) || $3 + 0 < lo[$2]) lo[$2] = $3 + 0; if ($4 + 0 > hi[$2]) hi[$2] = $4 + 0 }
        END { for (p in lo) printf "%s(provider = '\''%s'\'' AND log_id BETWEEN %d AND %d)", (n++ ? " OR " : "("), p, lo[p], hi[p]; print ")" }' "$PLAN/$1.ranges"
    printf " AND timestamp >= toDateTime64(%d, 3, 'UTC') AND timestamp < toDateTime64(%d, 3, 'UTC') AND %s" "$2" "$3" "$fetched"
}

load() {
    local m="$1" a="$2" b="$3"
    ct_load_unit_retrying history "$a" "$b" "$(unit_cond "$m" "$a" "$b")" \
        "timestamp >= toDateTime64($a, 3, 'UTC') AND timestamp < toDateTime64($b, 3, 'UTC') AND $fetched" timestamp
}

if [ -n "${CT_ONLY:-}" ]; then
    m="${CT_ONLY:0:6}"
    plan_month "$m" || die "could not plan $m"
    a="$(date -u -d "${CT_ONLY:0:8} ${CT_ONLY:8:2}:00" +%s)"
    IFS=$'\t' read -r a b _ < <(awk -F'\t' -v a="$a" '$1 == a' "$PLAN/$m.units") || true
    [ -n "${b:-}" ] || die "no unit starts at $CT_ONLY"
    CT_ATTEMPTS=1 load "$m" "$a" "$b" || die "unit $CT_ONLY failed"
    exit 0
fi

PAR="${CT_PARALLEL:-4}"
FAILED="$STATE_DIR/failed"; rm -f "$FAILED"
while IFS=$'\t' read -r m _ <&3; do
    plan_month "$m" || { warn "could not plan $m"; echo "$m" >> "$FAILED"; continue; }
    ch_query "SELECT toUnixTimestamp(from) FROM \`$DB\`.certificate_transparency_loads FINAL WHERE kind = 'history'" > "$PLAN/loaded" || die "could not read the ledger"
    while IFS=$'\t' read -r a b _ <&4; do
        ! grep -qx "$a" "$PLAN/loaded" || continue
        while [ "$(jobs -rp | wc -l)" -ge "$PAR" ]; do wait -n || true; done
        [ ! -e "$STATE_DIR/stop" ] || { log "stop file present; finishing the units in flight"; wait; exit 0; }
        # Units that keep failing are an outage or a bug, and either way not a reason to try the rest.
        [ "$(cat "$FAILED" 2>/dev/null | wc -l)" -lt "${CT_MAX_FAILED:-8}" ] || { wait; die "too many units failed; see above"; }
        ( load "$m" "$a" "$b" || echo "$m $a" >> "$FAILED" ) </dev/null &
    done 4< <(sort -rn "$PLAN/$m.units")
done 3< "$PLAN/months"
wait
[ ! -s "$FAILED" ] || die "$(wc -l < "$FAILED") units failed; run it again to continue"

want="$(cat "$PLAN"/*.units | wc -l)"
got="$(ch_query "SELECT count() FROM \`$DB\`.certificate_transparency_loads FINAL WHERE kind = 'history'")"
[ "$got" = "$want" ] || die "$got units in the ledger, $want in the plan"
state_set populated "$cutoff"
log "done: $want units, $(ch_query "SELECT formatReadableQuantity(sum(entries)) FROM \`$DB\`.certificate_transparency_loads FINAL WHERE kind = 'history'") entries fetched before $cutoff"
