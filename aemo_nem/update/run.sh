#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 20 5 8,11,14,18,22 * *
# timeout: 20h
# AEMO publishes a month's archive between the 8th and the 15th of the next one, and sometimes issues an
# old month again. So this runs a few times in the middle of the month, lists the archive until last
# month is in it, and loads whatever is not in aemo_files with that size.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
last="$(date -u -d "$(date -u +%Y-%m-01) - 1 month" +%Y-%m-01)"
if [ "$(date -u +%-d)" -ge 7 ] && [ "$(ch_query "SELECT count() FROM \`$DB\`.aemo_files WHERE archive_month = '$last'")" = 0 ]; then
    rm -f "$STATE_DIR/files.tsv"
fi
# populate opens the lock file again and takes the lock itself.
exec "$DATASET_DIR/populate/run.sh"
