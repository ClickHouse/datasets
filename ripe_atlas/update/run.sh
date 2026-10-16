#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 10 11 * * *
# timeout: 8h
# Daily. The connection dumps age out after about thirty days, so this must not be allowed to
# fall behind by more than that - the FTP archives can always be caught up, those cannot.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
rm -rf "$STATE_DIR/listing"
exec "$DATASET_DIR/populate/run.sh"
