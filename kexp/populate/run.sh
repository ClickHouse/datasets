#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 12h
# Every play KEXP has published, January 2001 to today, and the four small tables.
#
# About 311 months at ~31 requests each - one UTC day per request - so roughly 9,500 requests,
# 1.5-3 s apiece; with two months in flight about three hours. Months already in the ledger are
# skipped, so it is safe to interrupt and run again, and a month interrupted between its insert and
# its ledger row is simply loaded again on top of itself, which the ReplacingMergeTree turns into a
# no-op.
#
#   KEXP_JOBS=2                  months in flight (default 2: two requests at a time)
#   KEXP_MONTHS=2015-01,2020-06  only these months, whether loaded or not - smoke tests, repairs
#   KEXP_LISTS="hosts programs"  only these of the small tables (default all four; "" for none)
#
# Oldest first. kexp_plays is ordered by id, so the order the backfill goes in has no effect on
# the finished table; oldest first just makes "how far has it got" one number.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

if [ "${1:-}" = "--unit" ]; then
    kexp_load_month "$2"
    exit $?
fi

ensure_prereqs clickhouse curl jq python3
create_tables
kexp_check_columns
kexp_check_start

kexp_load_lists

if [ -n "${KEXP_MONTHS:-}" ]; then
    mapfile -t todo < <(tr ',' '\n' <<<"$KEXP_MONTHS")
else
    done_f="$WORK_DIR/loaded.txt"
    ch_query "SELECT formatDateTime(month, '%Y-%m') FROM \`$DB\`.kexp_plays_months FINAL" | sort -u > "$done_f"
    mapfile -t all < <(kexp_months)
    # A short list of all months would mean the month arithmetic broke, not that there is no work.
    [ "${#all[@]}" -gt 300 ] || die "only ${#all[@]} months from $KEXP_FIRST_MONTH to today; the month list is wrong"
    # comm rather than the awk "NR == FNR" idiom, which reads every line as done when the ledger
    # file is empty - that is, on the first run.
    mapfile -t todo < <(comm -23 <(printf '%s\n' "${all[@]}" | sort) "$done_f")
    # The current month is never done: it is still being broadcast.
    cur="$(date -u +%Y-%m)"
    printf '%s\n' "${todo[@]}" | grep -qx "$cur" || todo+=("$cur")
fi
kexp_load_months "${todo[@]}"
log "done: $(ch_query "SELECT count() FROM \`$DB\`.kexp_plays FINAL") plays in $(ch_query "SELECT count() FROM \`$DB\`.kexp_plays_months FINAL") months"
