#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 25 4 * * 3
# timeout: 6h
# Weekly. PLATEAU adds municipalities each fiscal year and FLATEAU re-converts as it does, but the
# manifest is the only signal: when items.parquet changes the whole collection is reloaded - about
# 12 GiB and well under an hour - and otherwise the run exits after one 175 KB download.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
exec "$DATASET_DIR/populate/run.sh"
