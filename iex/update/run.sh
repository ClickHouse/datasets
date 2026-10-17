#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 40 10 * * *
# timeout: 24h
# Daily. IEX publishes a day's capture the following morning, so this finds one new file on a
# trading day and nothing at a weekend.
#
# It asks the index rather than guessing dates: market holidays are not a fixed list, half days
# exist, and the capture for a day IEX did not trade is simply absent.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
# The index is refetched every run; it is 1.4 MB and it is the only way to learn about a new day.
rm -f "$WORK_DIR/hist.json"
exec "$DATASET_DIR/populate/run.sh"
