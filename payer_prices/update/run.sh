#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 30 6 * * *
# timeout: 20h
# disk: 200G
# Daily. Each insurer publishes its edition on its own day - UnitedHealthcare and Anthem on the
# 1st, Aetna the 5th, HCSC the 20th, Centene around the 27th - and asking every day costs a few
# requests per source when nothing is new (UnitedHealthcare's listing is 40 MB). A new edition is
# collected the day it appears; the long timeout is for an Anthem edition, an 11.5 GB index.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3 zstd
create_tables
pp_run
