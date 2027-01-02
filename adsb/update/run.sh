#!/usr/bin/env bash
# runner: machine
# cpu: 32
# memory: 128G
# disk: 1000G
# mode: cron
# schedule: 0 */6 * * *
# timeout: 20h
# Keeps `planes` current from the upstream archives, and fills any hole left behind.
#
# The loop runs over *every* unit from the start of each feed to today and loads whatever the
# ledger does not already account for. It is not a cursor. A cursor - which is what this script
# used to be, resuming from `max(date) + 1` - cannot go back: the first day the source fails to
# supply is stepped over, and the next run starts after it, so the hole is permanent and silent.
# adsb.lol has outages often enough for that to matter.
#
# A unit is retried every run until it either loads or is recorded `absent`, which happens only
# after ADSB_GIVE_UP_DAYS of it not existing upstream. Both states live in `adsb_loads`, and the
# monitor reconciles that table against the dates actually present in `planes`.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse aws wget curl
create_tables
cd "$WORK_DIR"

# An empty ledger against a populated table would make the loop below reload everything, and a
# reload appends rather than replaces. Seed it from what is there instead.
if [ "$(ch_query "SELECT count() FROM \`$DB\`.adsb_loads FINAL")" = 0 ] && [ "$(table_rows planes)" != 0 ]; then
    adsb_seed_ledger
fi

GIVE_UP="${ADSB_GIVE_UP_DAYS:-7}"
# Only status 2 means "not there". Any other failure is ours, and calling that `absent` after a
# week hides it for good: 29 days of adsb.lol that were published were written off that way.
failed=0
LOL_FROM="${ADSBLOL_FROM:-2024-04-21}"    # the first day adsb.lol appears in the imported data
EXCH_FROM="${ADSBEXCHANGE_FROM:-2024-04-01}"

# ledger_has <source> <unit> - already loaded, or given up on
ledger_has() {
    [ "$(ch_query "SELECT count() FROM \`$DB\`.adsb_loads FINAL WHERE data_source = '$1' AND unit = '$2'")" != 0 ]
}
ledger_put() { # <source> <unit> <status> <rows> [note]
    ch_query "INSERT INTO \`$DB\`.adsb_loads (data_source, unit, status, rows_loaded, note)
              VALUES ('$1', '$2', '$3', $4, '${5:-}')"
}

# Anything older than this and still missing upstream is accepted as never published.
too_old() { [ "$(sql_scalar "toDate('$1') < today() - $GIVE_UP")" = 1 ]; }

log "adsb.lol: checking every day from $LOL_FROM"
d="$LOL_FROM"
today="$(today_utc)"
while [ "$d" \< "$today" ]; do
    if ledger_has 'adsb.lol' "$d"; then d="$(date_add "$d" '1 DAY')"; continue; fi
    before="$(table_rows planes)"
    rc=0; adsblol_load_day "$d" || rc=$?
    if [ "$rc" = 0 ]; then
        ledger_put 'adsb.lol' "$d" loaded "$(( $(table_rows planes) - before ))"
    elif [ "$rc" != 2 ]; then
        warn "adsb.lol $d: published, but the load failed; will retry"
        failed=$((failed + 1))
    elif too_old "$d"; then
        ledger_put 'adsb.lol' "$d" absent 0 'not published upstream'
        warn "adsb.lol $d: giving up, recorded absent"
    else
        log "adsb.lol $d: not available yet, will retry"
    fi
    d="$(date_add "$d" '1 DAY')"
done

log "adsbexchange: checking every month from $EXCH_FROM"
m="$EXCH_FROM"
this_month="$(sql_scalar "toStartOfMonth(today())")"
while [ "$m" \< "$this_month" ]; do
    if ledger_has 'adsbexchange' "$m"; then m="$(date_add "$m" '1 MONTH')"; continue; fi
    before="$(table_rows planes)"
    rc=0; adsbexchange_load_month "$m" || rc=$?
    if [ "$rc" = 0 ]; then
        ledger_put 'adsbexchange' "$m" loaded "$(( $(table_rows planes) - before ))"
    elif [ "$rc" != 2 ]; then
        warn "adsbexchange $m: published, but the load failed; will retry"
        failed=$((failed + 1))
    elif too_old "$m"; then
        ledger_put 'adsbexchange' "$m" absent 0 'not published upstream'
        warn "adsbexchange $m: giving up, recorded absent"
    else
        log "adsbexchange $m: not available yet, will retry"
    fi
    m="$(date_add "$m" '1 MONTH')"
done

log "done: $(printf "%'d" "$(table_rows planes)") rows, $(ch_query "SELECT count() FROM \`$DB\`.adsb_loads FINAL WHERE status = 'absent'") unit(s) recorded absent"
[ "$failed" = 0 ] || die "$failed unit(s) are published upstream but did not load"
