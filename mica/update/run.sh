#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 48 * * * *
# timeout: 6h
# Hourly. Bitstamp serves 24 hours of trades, so a day of failures is what it takes to lose one.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse python3
create_tables
rc=0
mica_trades || rc=1
mica_candles || rc=1
if [ "$(state_get daily)" != "$(today_utc)" ]; then
    if mica_markets && mica_casps; then state_set daily "$(today_utc)"; else rc=1; fi
fi
exit $rc
