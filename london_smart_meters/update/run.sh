#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 15 6 * * 1
# timeout: 12h
# Weekly, and it expects to find nothing.
#
# The trial ran from November 2011 to February 2014 and the published archive has not moved since
# August 2021. This is a finished dataset, not a feed, and the monitor deliberately does not check
# freshness - that would page every night about a project that ended twelve years ago.
#
# The check still runs, for the reason opsd's does: one HTTP HEAD a week is cheaper than finding
# out by accident that the publisher reissued the file, and a dataset whose updater was deleted is
# a dataset nobody notices has gone stale.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

remote="$(curl -sSI --fail --max-time 120 -L "$LSM_ZIP_URL" 2>/dev/null \
          | awk 'BEGIN{IGNORECASE=1}/^content-length:/{print $2+0}' | tail -1)"
[ -n "$remote" ] || die "could not reach the London Datastore"
log "the published archive is $(numfmt --to=iec "$remote"); the table holds $(table_rows london_smart_meters) readings"

have="$(table_rows london_smart_meters 2>/dev/null || echo 0)"
if [ "${have:-0}" -lt 160000000 ]; then
    log "the table is short; running the loader"
    exec "$DATASET_DIR/populate/run.sh"
fi
log "nothing to do"
