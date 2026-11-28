#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 72h
# Every day of the ABC's play logs, from 2014-04-27 to today: about 4,600 days, 11 million plays,
# 115,000 requests. With two days in flight the smoke test averaged about a second of wall time
# per page, so 30 to 35 hours. Safe to interrupt and to re-run - the ledger records whole days,
# the table is a ReplacingMergeTree on the play, and a re-run fetches only the days the ledger does
# not hold.
#
#   ABC_RADIO_JOBS=2                        days in flight (default 2)
#   ABC_RADIO_FROM=2019-07-01 ABC_RADIO_TO=2019-07-03   only this range (smoke tests)
#   ABC_RADIO_ONLY=2019-07-01,2024-01-26    only these days (smoke tests)
#
# Newest first, so the years anyone is most likely to ask about arrive first; the sort key does not
# care which end the table was filled from.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

if [ "${1:-}" = "--unit" ]; then
    abc_radio_load_day "$2"
    exit $?
fi

abc_radio_run
