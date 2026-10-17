#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 40 4 * * 3
# timeout: 6h
# Weekly, and it expects to find nothing.
#
# OPSD's last package is 2020-10-06. It was a funded research project, the funding ended, and the
# time series package has not moved since. This checks anyway - one HTTP request a week against a
# static index page - because the alternative is finding out that it restarted by accident, and
# because a dataset whose updater was deleted is a dataset nobody notices has gone stale.
#
# If the file ever does change, the loader replaces both tables whole: there is no incremental
# path and a 130 MB download does not need one.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

remote="$(curl -sSI --fail --max-time 60 -L "$OPSD_URL" 2>/dev/null \
          | awk 'BEGIN{IGNORECASE=1}/^content-length:/{print $2+0}' | tail -1)"
have="$(ch_query "SELECT ifNull(max(points), 0) FROM \`$DB\`.opsd_columns" 2>/dev/null || echo 0)"
[ -n "$remote" ] || die "could not reach $OPSD_URL"
log "the published file is $(numfmt --to=iec "$remote"); the table holds $(table_rows opsd) rows"

# Nothing to compare the byte count against without storing it, so the check that matters is
# whether the data reaches further than it did. A new package would extend the series.
newest="$(ch_query "SELECT ifNull(toString(max(time)), '') FROM \`$DB\`.opsd" 2>/dev/null || echo '')"
log "the loaded data ends at ${newest:-nothing}; OPSD's last package was 2020-10-06"
exec "$DATASET_DIR/populate/run.sh"
