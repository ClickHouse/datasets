#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 10 14 * * *
# timeout: 2h
# Daily, and a full reload.
#
# BEA publishes GDP three times for each quarter - advance, second and third estimates, a month
# apart - and each revises the quarters before it; the annual update every September revises five
# years at once and the comprehensive revision every five years revises everything back to 1929.
# There is no increment to fetch. Eighty-five megabytes and a minute is cheaper than working out
# what changed. 14:10 UTC is after the 8:30 Eastern release time.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl
bea_run
