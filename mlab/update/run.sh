#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 13 * * 1
# timeout: 24h
# Weekly, not daily: M-Lab's statistics pipeline has not published since March 2024, so this is a
# check that it has restarted rather than an expectation that it has. The cached bucket listing
# expires after a week, which is what this re-reads.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
rm -f "$STATE_DIR/keys.txt"
exec "$DATASET_DIR/populate/run.sh"
