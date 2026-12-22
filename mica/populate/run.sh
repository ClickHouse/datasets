#!/usr/bin/env bash
# runner: inline
# mode: once
# One-minute prices of every market since August 2011: about half a day at 8 requests a second.
# Trades are collected before every round, because Bitstamp only keeps them for a day.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse python3
create_tables
mica_markets
mica_casps
failed=0
while :; do
    mica_trades || warn "some trades could not be collected; the next round tries again"
    if mica_candles; then failed=0; else failed=$((failed + 1)); [ "$failed" -lt 5 ] || die "five rounds in a row failed"; sleep 60; continue; fi
    [ "$(cat "$WORK_DIR/more")" != 0 ] || break
done
log "done: $(table_rows mica_candles) minutes, $(table_rows mica_trades) trades"
