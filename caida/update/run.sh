#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 20 9 * * *
# timeout: 12h
# prefix2as is daily; the relationship and organisation files are monthly; the IXP snapshots are
# monthly to quarterly. A daily run catches all of them, and the ledger means the only work done
# on most days is the one new prefix2as file per family.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
rm -f "$STATE_DIR"/listing-*.html     # yesterday's directory listings do not have today's file
exec "$DATASET_DIR/populate/run.sh"
