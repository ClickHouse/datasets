#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 30 7 * * *
# timeout: 12h
# Daily. The archive uploads a day's files a little after midnight UTC the next day and rewrites
# them, complete, a day later; this runs mid-morning and loads every file whose mtime has been
# still for THIRD_EYE_SETTLE_HOURS (72 by default), so on a normal day it loads one raw file and
# one filtered one, about five days behind the calendar. A file rewritten after it was loaded no
# longer matches its ledger md5 and is replaced through a rebuild of its table - see lib.sh.
#
# Everything is the populate script, whose work list is "listed but not in the ledger, or in it
# under another md5" - so a missed day, a late upload and a rewrite all catch up here.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
exec "$DATASET_DIR/populate/run.sh"
